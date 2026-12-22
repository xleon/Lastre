import Foundation

/// Scans the git worktrees of the repositories below the repositories folder from Settings. The folder
/// is read at the start of every scan; with none set, or one that can't be used, nothing runs.
public struct WorktreesScanner: CleanupScanner {
    public static let mergedCategory = "worktrees.merged"
    public static let unmergedCategory = "worktrees.unmerged"

    public static let scannerID = "worktrees"
    public let id = WorktreesScanner.scannerID

    private let root: @Sendable () -> URL?
    private let git: Git
    private let runner: any CommandRunning
    private let home: URL

    public init(
        root: @escaping @Sendable () -> URL?,
        runner: any CommandRunning = ProcessRunner(),
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) {
        self.root = root
        self.runner = runner
        self.git = Git(runner: runner)
        self.home = home
    }

    /// The folder the snapshot was scanned from: a cache made for another folder doesn't apply.
    public var cacheKey: String? { root()?.standardizedFileURL.path }

    // MARK: Scan

    public func scan() async throws -> [CleanupCategory] {
        guard let root = usableRoot() else { return [] }
        let cwds = await workingDirectories()
        var merged: [CleanupItem] = []
        var unmerged: [CleanupItem] = []
        for repo in RepoFinder.find(root: root) {
            try Task.checkCancellation()
            let listed: [ListedWorktree]
            do {
                listed = try await worktrees(of: repo)
            } catch let error as CommandError {
                if case .launchFailed = error { throw CleanupScanError.toolMissing("git") }
                continue
            } catch is CleanupScanError {
                continue  // a broken repository doesn't hide the others
            }
            let candidates = listed.filter { !$0.isPrunable && Self.isShown($0, repo: repo, root: root) }
            guard !candidates.isEmpty else { continue }
            let targets = await Merge.targets(in: repo, git: git)
            for worktree in candidates {
                try Task.checkCancellation()
                let isMerged = await Merge.isMerged(head: worktree.head, targets: targets, in: repo, git: git)
                let lock = await lock(for: worktree, repo: repo, isMerged: isMerged, cwds: cwds)
                let item = CleanupItem(
                    id: Self.itemID(worktree.path),
                    name: .verbatim(worktree.path.lastPathComponent),
                    detail: [repo.lastPathComponent, Self.branchText(worktree)],
                    date: await commitDate(of: worktree),
                    bytes: try await size(of: worktree.path),
                    lock: lock,
                    actions: [.gitWorktreeRemove(repo: repo, path: worktree.path)]
                )
                if isMerged, lock != .uncommittedChanges { merged.append(item) } else { unmerged.append(item) }
            }
        }
        return [
            CleanupCategory(id: Self.mergedCategory, isSafe: true, items: merged.sortedBySize()),
            CleanupCategory(id: Self.unmergedCategory, isSafe: false, items: unmerged.sortedBySize()),
        ].filter { !$0.items.isEmpty }
    }

    // MARK: Revalidation

    /// Reads again what can have changed since the scan: git's lock, uncommitted changes, a process
    /// working inside and, for a detached HEAD, commits that exist nowhere else. A folder that can't be
    /// used locks everything.
    public func revalidate(_ items: [CleanupItem]) async -> [CleanupItem.ID: LockReason] {
        guard usableRoot() != nil else {
            return Dictionary(uniqueKeysWithValues: items.map { ($0.id, LockReason.reposFolderUnavailable) })
        }
        let cwds = await workingDirectories()
        var locks: [CleanupItem.ID: LockReason] = [:]
        var listings: [URL: [ListedWorktree]?] = [:]
        var targets: [URL: [String]] = [:]
        for item in items {
            guard case let .gitWorktreeRemove(repo, path)? = item.actions.first else { continue }
            if listings[repo] == nil { listings[repo] = .some(try? await worktrees(of: repo)) }
            // git can't say what is in the repository: don't delete from it.
            guard let listing = listings[repo] ?? nil else { locks[item.id] = .inUse; continue }
            let resolved = PathGuard.resolve(path)
            // Gone since the scan: `git worktree remove` will just fail.
            guard let worktree = listing.first(where: { PathGuard.resolve($0.path) == resolved }) else { continue }
            // Merged as the scan decides it: a squash-merged detached HEAD is in no ref, and only being
            // merged keeps it from counting as commits nothing else has.
            var isMerged = false
            if worktree.isDetached {
                if targets[repo] == nil { targets[repo] = await Merge.targets(in: repo, git: git) }
                isMerged = await Merge.isMerged(head: worktree.head, targets: targets[repo] ?? [], in: repo, git: git)
            }
            if let lock = await lock(for: worktree, repo: repo, isMerged: isMerged, cwds: cwds) { locks[item.id] = lock }
        }
        return locks
    }

    // MARK: Pieces

    /// The folder if it exists and isn't too broad, resolved.
    private func usableRoot() -> URL? {
        guard let root = root(), ReposFolderValidator.validate(root, home: home) == nil else { return nil }
        return PathGuard.resolve(root)
    }

    /// Worktrees inside the folder only; the repository's own checkout is never listed.
    private static func isShown(_ worktree: ListedWorktree, repo: URL, root: URL) -> Bool {
        let path = PathGuard.resolve(worktree.path)
        return path != PathGuard.resolve(repo) && PathGuard.isInside(path, of: root, strictly: true)
    }

    private func worktrees(of repo: URL) async throws -> [ListedWorktree] {
        let result = try await git.run(["worktree", "list", "--porcelain", "-z"], in: repo)
        guard result.status == 0 else { throw CleanupScanError.failed("git worktree list") }
        return WorktreeList.parse(Data(result.stdout.utf8))
    }

    /// By priority: locked by git, uncommitted changes, in use by a process, commits nothing else has.
    private func lock(for worktree: ListedWorktree, repo: URL, isMerged: Bool, cwds: [URL]?) async -> LockReason? {
        if worktree.isLocked { return .gitLocked(worktree.lockReason) }
        if await hasChanges(worktree.path) { return .uncommittedChanges }
        if Self.isInUse(worktree.path, cwds: cwds) { return .inUse }
        if worktree.isDetached, !isMerged, await !isReachable(worktree, in: repo) { return .unreachableCommits }
        return nil
    }

    /// Anything `git status` reports, untracked files included. When git can't say, assume changes.
    private func hasChanges(_ path: URL) async -> Bool {
        guard let result = try? await git.run(["status", "--porcelain=v1", "-z", "--untracked-files=normal"], in: path),
              result.status == 0 else { return true }
        return !result.stdout.isEmpty
    }

    /// Whether some branch, remote branch or tag contains the commit. When git can't say, assume not,
    /// which locks the worktree.
    private func isReachable(_ worktree: ListedWorktree, in repo: URL) async -> Bool {
        let output = await git.output(
            ["for-each-ref", "--contains", worktree.head, "--count=1", "--format=%(refname)",
             "refs/heads", "refs/remotes", "refs/tags"],
            in: repo)
        return output?.isEmpty == false
    }

    private func commitDate(of worktree: ListedWorktree) async -> Date? {
        guard let text = await git.output(["log", "-1", "--format=%ct"], in: worktree.path),
              let seconds = TimeInterval(text) else { return nil }
        return Date(timeIntervalSince1970: seconds)
    }

    /// Size on disk, off the cooperative pool and cancellable.
    private func size(of url: URL) async throws -> Int64 {
        let task = Task.detached(priority: .utility) { try DirectorySizer.allocatedBytes(of: url) }
        return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }

    // MARK: Processes

    /// The working directory of every process of the current user (one `lsof` call), or `nil` when
    /// `lsof` couldn't run: then every worktree counts as in use.
    private func workingDirectories() async -> [URL]? {
        let arguments = ["-a", "-d", "cwd", "-u", String(getuid()), "-Fn"]
        guard let result = try? await runner.run(URL(filePath: "/usr/sbin/lsof"), arguments, timeout: .seconds(20)),
              result.status == 0 || !result.stdout.isEmpty else { return nil }
        let own = "p\(getpid())"
        var isOwn = false
        var urls: [URL] = []
        for line in result.stdout.split(separator: "\n") {
            if line.hasPrefix("p") {
                isOwn = line == own
            } else if line.hasPrefix("n/"), !isOwn {
                urls.append(URL(filePath: String(line.dropFirst())))
            }
        }
        return urls
    }

    private static func isInUse(_ path: URL, cwds: [URL]?) -> Bool {
        guard let cwds else { return true }
        let path = PathGuard.resolve(path)
        return cwds.contains { PathGuard.isInside($0.standardizedFileURL, of: path, strictly: false) }
    }

    // MARK: Presentation data

    static func itemID(_ path: URL) -> String { "worktree." + path.path }

    private static func branchText(_ worktree: ListedWorktree) -> String {
        if let branch = worktree.branch { return branch }
        return "detached " + worktree.head.prefix(7)
    }
}

extension Array where Element == CleanupItem {
    fileprivate func sortedBySize() -> [CleanupItem] {
        sorted { $0.bytes != $1.bytes ? $0.bytes > $1.bytes : $0.id < $1.id }
    }
}
