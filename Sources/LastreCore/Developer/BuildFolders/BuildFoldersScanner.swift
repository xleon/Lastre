import Foundation

/// Scans the build folders git ignores in the repositories below the repositories folder from
/// Settings. Linked worktrees are left to `WorktreesScanner`, which removes them whole.
public struct BuildFoldersScanner: CleanupScanner {
    public static let staleCategory = "build.stale"
    public static let recentCategory = "build.recent"

    public static let scannerID = "buildFolders"
    public let id = BuildFoldersScanner.scannerID

    /// Not used for longer than this is checked by default.
    static let staleAge: TimeInterval = 14 * 24 * 60 * 60
    public static let defaultMinItemBytes: Int64 = 20 * 1_048_576
    private static let scripting: Set<String> = ["node", "bun", "deno"]

    private let root: @Sendable () -> URL?
    private let git: Git
    private let home: URL
    private let now: @Sendable () -> Date
    private let processes: @Sendable () -> [RunningProcess]
    private let minItemBytes: Int64

    public init(
        root: @escaping @Sendable () -> URL?,
        runner: any CommandRunning = ProcessRunner(),
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        now: @escaping @Sendable () -> Date = { Date() },
        processes: @escaping @Sendable () -> [RunningProcess] = { ProcessReader().runningProcesses() },
        minItemBytes: Int64 = BuildFoldersScanner.defaultMinItemBytes
    ) {
        self.root = root
        self.git = Git(runner: runner)
        self.home = home
        self.now = now
        self.processes = processes
        self.minItemBytes = minItemBytes
    }

    /// The folder the snapshot was scanned from: a cache made for another folder doesn't apply.
    public var cacheKey: String? { root()?.standardizedFileURL.path }

    // MARK: Scan

    private struct Candidate {
        var repo: URL
        var path: URL
        var relativePath: String
        var kind: BuildFolderKind
        var bytes: Int64
        var lastUse: Date?
    }

    public func scan() async throws -> [CleanupCategory] {
        guard let root = usableRoot() else { return [] }
        let pathGuard = PathGuard(home: home, reposFolder: self.root)
        var candidates: [Candidate] = []
        for repo in RepoFinder.find(root: root) {
            try Task.checkCancellation()
            for relativePath in try await ignoredFolders(of: repo) {
                try Task.checkCancellation()
                let path = repo.appending(path: relativePath, directoryHint: .notDirectory)
                // Only what could be deleted is listed: name, marker, not a symlink, no checkout inside.
                guard let kind = BuildFolderKind.kind(of: path),
                      (try? pathGuard.validate(.removeBuildFolder(repo: repo, path: path))) != nil else { continue }
                let bytes = try await size(of: path)
                // git also lists a folder it doesn't ignore itself when all its contents are (`target/*`).
                guard bytes >= minItemBytes, (try? await git.allowsRemoving(buildFolder: path, of: repo)) == true else { continue }
                candidates.append(Candidate(
                    repo: repo, path: path, relativePath: relativePath, kind: kind, bytes: bytes,
                    lastUse: Self.lastUse(of: path, in: repo)))
            }
        }
        guard !candidates.isEmpty else { return [] }

        let running = await runningProcesses()
        var stale: [CleanupItem] = []
        var recent: [CleanupItem] = []
        for candidate in candidates {
            let isStale = isStale(candidate.lastUse)
            let category = isStale ? Self.staleCategory : Self.recentCategory
            // The category is part of the id: the selection is kept by id, and a folder checked as
            // stale must not stay checked once it's rebuilt and moves to recent.
            let item = CleanupItem(
                id: "\(category):\(candidate.path.path)",
                name: .verbatim("\(candidate.repo.lastPathComponent)/\(candidate.relativePath)"),
                detail: [candidate.kind.label],
                date: candidate.lastUse,
                bytes: candidate.bytes,
                lock: running.isUsing(candidate.path) ? .inUse : nil,
                actions: [.removeBuildFolder(repo: candidate.repo, path: candidate.path)]
            )
            if isStale { stale.append(item) } else { recent.append(item) }
        }
        let largestFirst: (CleanupItem, CleanupItem) -> Bool = { $0.bytes != $1.bytes ? $0.bytes > $1.bytes : $0.id < $1.id }
        return [
            CleanupCategory(id: Self.staleCategory, isSafe: true, items: stale.sorted(by: largestFirst)),
            CleanupCategory(id: Self.recentCategory, isSafe: false, items: recent.sorted(by: largestFirst)),
        ].filter { !$0.items.isEmpty }
    }

    // MARK: Revalidation

    public func revalidate(_ items: [CleanupItem]) async -> [CleanupItem.ID: LockReason] {
        guard usableRoot() != nil else {
            return Dictionary(items.map { ($0.id, .reposFolderUnavailable) }, uniquingKeysWith: { first, _ in first })
        }
        let running = await runningProcesses()
        var locks: [CleanupItem.ID: LockReason] = [:]
        for item in items {
            for case let .removeBuildFolder(repo, path) in item.actions {
                // Built again since the scan: it isn't the unused folder the user saw checked.
                let rebuilt = item.id.hasPrefix(Self.staleCategory + ":")
                    && FileManager.default.fileExists(atPath: path.path)
                    && !isStale(Self.lastUse(of: path, in: repo))
                if rebuilt || running.isUsing(path) { locks[item.id] = .inUse }
            }
        }
        return locks
    }

    // MARK: Folders

    private func usableRoot() -> URL? {
        guard let root = root(), ReposFolderValidator.validate(root, home: home) == nil else { return nil }
        return root
    }

    /// The folders git ignores as a whole, relative to the repository. A repository git can't read
    /// yields none, so it doesn't hide the others.
    private func ignoredFolders(of repo: URL) async throws -> [String] {
        let result: CommandResult
        do {
            result = try await git.run(["ls-files", "-o", "-i", "--exclude-standard", "--directory", "-z"], in: repo)
        } catch let error as CommandError {
            if case .launchFailed = error { throw CleanupScanError.toolMissing("git") }
            return []
        }
        guard result.status == 0 else { return [] }
        return result.stdout.split(separator: "\0").filter { $0.hasSuffix("/") }.map { String($0.dropLast()) }
    }

    private func size(of url: URL) async throws -> Int64 {
        let task = Task.detached(priority: .utility) { try DirectorySizer.allocatedBytes(of: url) }
        return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }

    // MARK: Last use

    private func isStale(_ lastUse: Date?) -> Bool {
        guard let lastUse else { return false }
        return now().timeIntervalSince(lastUse) > Self.staleAge
    }

    /// The newest of the folder's own dates (two levels deep) and the repository's last commit,
    /// checkout or pull. The folder's dates alone would give `node_modules` its install date.
    static func lastUse(of folder: URL, in repo: URL) -> Date? {
        let fileManager = FileManager.default
        var urls = [folder, repo.appending(path: ".git/logs/HEAD")]
        var level = [folder]
        for _ in 0..<2 {
            level = level.flatMap { (try? fileManager.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil)) ?? [] }
            urls += level
        }
        return urls.compactMap { (try? fileManager.attributesOfItem(atPath: $0.path))?[.modificationDate] as? Date }.max()
    }

    // MARK: Processes

    /// The processes with their paths resolved, read once for all the folders they're compared with.
    private struct Running: Sendable {
        var processes: [RunningProcess]

        /// An empty list means the read failed: every folder counts as in use.
        func isUsing(_ folder: URL) -> Bool {
            guard !processes.isEmpty else { return true }
            let folder = PathGuard.resolve(folder)
            let project = folder.lastPathComponent == "node_modules" ? folder.deletingLastPathComponent() : nil
            return processes.contains { process in
                if PathGuard.isInside(process.executable, of: folder, strictly: false) { return true }
                guard let project, let cwd = process.workingDirectory,
                      BuildFoldersScanner.scripting.contains(process.executable.lastPathComponent) else { return false }
                return PathGuard.isInside(cwd, of: project, strictly: false)
            }
        }
    }

    private func runningProcesses() async -> Running {
        let processes = processes
        return await Task.detached(priority: .utility) {
            Running(processes: processes().map {
                RunningProcess(
                    executable: PathGuard.resolve($0.executable),
                    workingDirectory: $0.workingDirectory.map(PathGuard.resolve))
            })
        }.value
    }
}
