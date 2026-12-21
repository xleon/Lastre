import Foundation

/// Runs `claude -p "/usage"` and parses the result. Reads no credentials and never logs or stores the output.
public struct ClaudeUsageReader: Sendable {
    static let arguments = ["-p", "/usage", "--safe-mode", "--no-session-persistence", "--output-format", "stream-json", "--verbose"]
    static let candidates = [
        "~/.local/bin/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude", "~/.claude/local/claude",
    ]
    static let timeout: Duration = .seconds(15)

    var locator: BinaryLocator
    /// Builds the runner for one read, given the extra environment the child needs.
    var makeRunner: @Sendable ([String: String]) -> any CommandRunning
    var path: @Sendable () -> String?

    public init() {
        self.init(
            locator: BinaryLocator(name: "claude", candidates: Self.candidates),
            makeRunner: { ProcessRunner(environment: $0) },
            path: { ProcessInfo.processInfo.environment["PATH"] }
        )
    }

    init(
        locator: BinaryLocator,
        makeRunner: @escaping @Sendable ([String: String]) -> any CommandRunning,
        path: @escaping @Sendable () -> String?
    ) {
        self.locator = locator
        self.makeRunner = makeRunner
        self.path = path
    }

    public func read() async -> Result<SubscriptionUsage, UsageFailure> {
        guard let binary = locator.locate() else { return .failure(.notInstalled) }
        // npm installs make `claude` a `#!/usr/bin/env node` script, so its folder must be on PATH.
        let extra = [binary.deletingLastPathComponent().path, "/opt/homebrew/bin", "/usr/local/bin"]
        let childPath = (extra + (path().map { [$0] } ?? [])).joined(separator: ":")
        let runner = makeRunner(["PATH": childPath])
        guard let result = try? await runner.run(binary, Self.arguments, timeout: Self.timeout), result.status == 0 else {
            return .failure(.failed)
        }
        return ClaudeUsageParser.parse(Data(result.stdout.utf8))
    }
}
