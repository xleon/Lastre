import Foundation

public struct CleanupProgress: Sendable, Equatable {
    public var done: Int
    public var total: Int

    public init(done: Int, total: Int) {
        self.done = done
        self.total = total
    }
}

/// What a batch did. `freed` is the sum of the sizes of the items that were deleted successfully,
/// an estimate: it is not measured with `df`, which APFS snapshots and other processes skew.
public struct CleanupReport: Sendable, Equatable {
    public var freed: Int64
    public var succeeded: [CleanupItem.ID]
    public var failed: [CleanupItem.ID]
    /// Locked by revalidation, or never reached because the batch was cancelled.
    public var skipped: [CleanupItem.ID]

    public init(freed: Int64 = 0, succeeded: [CleanupItem.ID] = [], failed: [CleanupItem.ID] = [], skipped: [CleanupItem.ID] = []) {
        self.freed = freed
        self.succeeded = succeeded
        self.failed = failed
        self.skipped = skipped
    }
}

/// Runs deletions, one item at a time and one batch at a time across the whole app. Before each item
/// it asks the scanner again whether it is still free (and checks Xcode for sensitive categories),
/// then validates every action against the `PathGuard`. Nothing goes to the Trash.
public actor CleanupExecutor {
    private let pathGuard: PathGuard
    private let runner: any CommandRunning
    private let xcode: any XcodeStatus
    private let fileManager = FileManager.default

    private var isBusy = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    public init(pathGuard: PathGuard, runner: any CommandRunning = ProcessRunner(), xcode: any XcodeStatus) {
        self.pathGuard = pathGuard
        self.runner = runner
        self.xcode = xcode
    }

    /// Deletes the items of `categories` (pass only what was selected). `progress` is called after
    /// each item, whatever its outcome.
    public func clean(
        _ categories: [CleanupCategory],
        using scanner: any CleanupScanner,
        progress: @Sendable (CleanupProgress) -> Void = { _ in }
    ) async -> CleanupReport {
        await acquire()
        defer { release() }

        let entries = categories.flatMap { category in category.items.map { (category, $0) } }
        var report = CleanupReport()
        progress(CleanupProgress(done: 0, total: entries.count))
        for (index, (category, item)) in entries.enumerated() {
            if Task.isCancelled {
                report.skipped.append(contentsOf: entries[index...].map(\.1.id))
                break
            }
            if await isLocked(item, in: category, scanner: scanner) {
                report.skipped.append(item.id)
            } else if await run(item) {
                report.freed += item.bytes
                report.succeeded.append(item.id)
                await scanner.didDelete(item.id)
            } else {
                report.failed.append(item.id)
            }
            progress(CleanupProgress(done: index + 1, total: entries.count))
        }
        return report
    }

    // MARK: Revalidation

    private func isLocked(_ item: CleanupItem, in category: CleanupCategory, scanner: any CleanupScanner) async -> Bool {
        if item.isLocked { return true }
        if category.xcodeSensitive, await xcode.isRunning() { return true }
        return await scanner.revalidate([item])[item.id] != nil
    }

    // MARK: Actions

    private func run(_ item: CleanupItem) async -> Bool {
        do {
            for action in item.actions {
                try pathGuard.validate(action)
            }
            for action in item.actions {
                try await perform(action)
            }
            return true
        } catch {
            return false
        }
    }

    private struct ActionFailed: Error {}

    private func perform(_ action: CleanupAction) async throws {
        switch action {
        case let .emptyDirectory(url):
            guard fileManager.fileExists(atPath: url.path) else { return }
            for child in try fileManager.contentsOfDirectory(at: url, includingPropertiesForKeys: nil) {
                try fileManager.removeItem(at: child)
            }
        case let .removeDirectory(url):
            guard fileManager.fileExists(atPath: url.path) else { return }
            try fileManager.removeItem(at: url)
        case let .simctl(arguments):
            try await expectSuccess(URL(filePath: "/usr/bin/xcrun"), ["simctl"] + arguments, timeout: .seconds(600))
        case let .gitWorktreeRemove(repo, path):
            // Never `--force`: git itself refuses a worktree with changes.
            try await expectSuccess(
                URL(filePath: "/usr/bin/git"), ["-C", repo.path, "worktree", "remove", path.path], timeout: .seconds(120))
        case let .removeBuildFolder(repo, path):
            try await removeBuildFolder(path, of: repo)
        }
    }

    /// Git confirms, right before deleting, that the folder is still ignored and holds nothing tracked.
    private func removeBuildFolder(_ path: URL, of repo: URL) async throws {
        guard fileManager.fileExists(atPath: path.path) else { return }
        let repo = PathGuard.resolve(repo)
        let folder = PathGuard.resolve(path)
        let relative = folder.pathComponents.dropFirst(repo.pathComponents.count).joined(separator: "/")
        let git = Git(runner: runner)
        // `check-ignore` fails with `--literal-pathspecs`; only `ls-files` takes it.
        guard try await git.run(["check-ignore", "-q", "--", relative], in: repo).status == 0 else { throw ActionFailed() }
        let tracked = try await git.run(["--literal-pathspecs", "ls-files", "-z", "--", relative], in: repo)
        guard tracked.status == 0, tracked.stdout.isEmpty else { throw ActionFailed() }
        try fileManager.removeItem(at: folder)
    }

    private func expectSuccess(_ executable: URL, _ arguments: [String], timeout: Duration) async throws {
        let result = try await runner.run(executable, arguments, timeout: timeout)
        guard result.status == 0 else { throw ActionFailed() }
    }

    // MARK: Serialization

    /// Actor methods can interleave at every `await`; this keeps batches strictly one after another.
    private func acquire() async {
        if isBusy {
            await withCheckedContinuation { waiters.append($0) }
        } else {
            isBusy = true
        }
    }

    private func release() {
        if waiters.isEmpty {
            isBusy = false
        } else {
            waiters.removeFirst().resume()
        }
    }
}
