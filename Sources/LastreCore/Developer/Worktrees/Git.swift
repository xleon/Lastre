import Foundation

/// `/usr/bin/git -C <directory> …` through a `CommandRunning`, so scans can be tested.
struct Git: Sendable {
    static let executable = URL(filePath: "/usr/bin/git")

    let runner: any CommandRunning

    func run(_ arguments: [String], in directory: URL, timeout: Duration = .seconds(30)) async throws -> CommandResult {
        try await runner.run(Self.executable, ["-C", directory.path] + arguments, timeout: timeout)
    }

    /// Standard output of a command that succeeded, trimmed; `nil` when it failed or couldn't run.
    func output(_ arguments: [String], in directory: URL) async -> String? {
        guard let result = try? await run(arguments, in: directory), result.status == 0 else { return nil }
        return result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
