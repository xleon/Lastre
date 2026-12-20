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

    @discardableResult
    func git(_ arguments: String..., in directory: URL) throws -> String {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/git")
        process.arguments = ["-C", directory.path, "-c", "user.name=Test", "-c", "user.email=test@example.com",
                             "-c", "commit.gpgsign=false", "-c", "init.defaultBranch=main"] + arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// A repository on `main` with one commit that writes `file`.
    func repository(_ name: String, in parent: URL? = nil) throws -> URL {
        let repo = (parent ?? root).appending(path: name)
        try FileManager.default.createDirectory(at: repo, withIntermediateDirectories: true)
        try git("init", "-q", in: repo)
        try write("base\n", to: "file", in: repo)
        try git("add", "-A", in: repo)
        try git("commit", "-q", "-m", "base", in: repo)
        return repo
    }

    func write(_ text: String, to file: String, in directory: URL) throws {
        try text.write(to: directory.appending(path: file), atomically: true, encoding: .utf8)
    }

    func commit(_ text: String, in directory: URL, message: String = "change") throws {
        try write(text, to: "file", in: directory)
        try git("commit", "-q", "-am", message, in: directory)
    }

    /// `git worktree add` of a new branch (or detached) and returns the worktree's path.
    func worktree(_ name: String, branch: String? = nil, of repo: URL, at parent: URL? = nil) throws -> URL {
        let path = (parent ?? repo.appending(path: ".claude/worktrees")).appending(path: name)
        if let branch {
            try git("worktree", "add", "-q", "-b", branch, path.path, in: repo)
        } else {
            try git("worktree", "add", "-q", "--detach", path.path, in: repo)
        }
        return path
    }

    func scanner(runner: any CommandRunning = ProcessRunner(), root: URL? = nil) -> WorktreesScanner {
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
