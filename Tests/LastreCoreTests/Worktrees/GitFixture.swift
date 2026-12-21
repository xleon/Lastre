import Foundation
@testable import LastreCore

/// A sandbox with real git repositories: `root/<name>` repositories, a fake home and an outside folder.
final class GitFixture: @unchecked Sendable {
    let base: URL
    let home: URL
    let root: URL
    let outside: URL

    init() throws {
        // Resolved, because git prints real paths (`/private/var/…`).
        let temporary = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
        base = temporary.appending(path: "lastre-\(UUID().uuidString)")
        home = base.appending(path: "home")
        root = base.appending(path: "home/Projects")
        outside = base.appending(path: "outside")
        for url in [root, outside] { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) }
    }

    deinit { try? FileManager.default.removeItem(at: base) }

    /// Runs git without the machine's global and system config: hooks set there (`core.hooksPath`),
    /// filters or signing would run on every commit and checkout, making the tests slow and dependent
    /// on whoever runs them.
    static let runner = ProcessRunner(environment: ["GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1"])

    @discardableResult
    func git(_ arguments: String..., in directory: URL) async throws -> String {
        // Through `ProcessRunner`, not a blocking `Process`: waiting synchronously inside async tests
        // would starve the cooperative pool and delay other suites' timers.
        let result = try await Self.runner.run(
            URL(filePath: "/usr/bin/git"),
            ["-C", directory.path, "-c", "user.name=Test", "-c", "user.email=test@example.com",
             "-c", "commit.gpgsign=false", "-c", "init.defaultBranch=main"] + arguments,
            timeout: .seconds(60))
        return result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// A repository on `main` with one commit that writes `file`.
    func repository(_ name: String, in parent: URL? = nil) async throws -> URL {
        let repo = (parent ?? root).appending(path: name)
        try FileManager.default.createDirectory(at: repo, withIntermediateDirectories: true)
        try await git("init", "-q", in: repo)
        try write("base\n", to: "file", in: repo)
        try await git("add", "-A", in: repo)
        try await git("commit", "-q", "-m", "base", in: repo)
        return repo
    }

    func write(_ text: String, to file: String, in directory: URL) throws {
        try text.write(to: directory.appending(path: file), atomically: true, encoding: .utf8)
    }

    func commit(_ text: String, in directory: URL, message: String = "change") async throws {
        try write(text, to: "file", in: directory)
        try await git("commit", "-q", "-am", message, in: directory)
    }

    /// `git worktree add` of a new branch (or detached) and returns the worktree's path.
    func worktree(_ name: String, branch: String? = nil, of repo: URL, at parent: URL? = nil) async throws -> URL {
        let path = (parent ?? repo.appending(path: ".claude/worktrees")).appending(path: name)
        if let branch {
            try await git("worktree", "add", "-q", "-b", branch, path.path, in: repo)
        } else {
            try await git("worktree", "add", "-q", "--detach", path.path, in: repo)
        }
        return path
    }

    func scanner(runner: any CommandRunning = GitFixture.runner, root: URL? = nil) -> WorktreesScanner {
        let folder = root ?? self.root
        return WorktreesScanner(root: { folder }, runner: runner, home: home)
    }
}

/// Counts what runs, for the tests that assert nothing does.
final class RecordingRunner: CommandRunning, @unchecked Sendable {
    private let lock = NSLock()
    private var _calls = 0
    var calls: Int { lock.withLock { _calls } }

    func run(_ executable: URL, _ arguments: [String], timeout: Duration) async throws -> CommandResult {
        lock.withLock { _calls += 1 }
        return CommandResult(status: 1)
    }
}

extension Array where Element == CleanupCategory {
    func item(named name: String) -> CleanupItem? {
        flatMap(\.items).first { $0.name == .verbatim(name) }
    }

    func category(of name: String) -> String? {
        first { $0.items.contains { $0.name == .verbatim(name) } }?.id
    }
}
