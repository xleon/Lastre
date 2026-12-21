import Foundation

/// Asks `codex app-server` for the ChatGPT plan's rate limits. Reads no credentials: the CLI uses its own
/// sign-in. Never logs or stores what it receives.
public struct CodexUsageReader: Sendable {
    static let arguments = ["app-server"]
    static let candidates = [
        "/opt/homebrew/bin/codex", "~/.local/bin/codex", "/usr/local/bin/codex",
    ]
    static let timeout: Duration = .seconds(15)

    var locator: BinaryLocator
    /// Builds the runner for one read, given the extra environment the child needs.
    var makeRunner: @Sendable ([String: String]) -> any LineSessionStarting
    var path: @Sendable () -> String?

    public init() {
        self.init(
            locator: BinaryLocator(name: "codex", candidates: Self.candidates),
            makeRunner: { ProcessLineRunner(environment: $0) },
            path: { ProcessInfo.processInfo.environment["PATH"] }
        )
    }

    init(
        locator: BinaryLocator,
        makeRunner: @escaping @Sendable ([String: String]) -> any LineSessionStarting,
        path: @escaping @Sendable () -> String?
    ) {
        self.locator = locator
        self.makeRunner = makeRunner
        self.path = path
    }

    public func read() async -> Result<SubscriptionUsage, UsageFailure> {
        guard let binary = locator.locate() else { return .failure(.notInstalled) }
        // npm installs make `codex` a `#!/usr/bin/env node` script, so its folder must be on PATH.
        let extra = [binary.deletingLastPathComponent().path, "/opt/homebrew/bin", "/usr/local/bin"]
        let childPath = (extra + (path().map { [$0] } ?? [])).joined(separator: ":")
        guard let session = try? makeRunner(["PATH": childPath]).start(binary, Self.arguments) else {
            return .failure(.failed)
        }
        defer { session.close() }
        return await withTaskGroup(of: Result<SubscriptionUsage, UsageFailure>.self) { group in
            group.addTask { await Self.exchange(session) }
            group.addTask {
                try? await Task.sleep(for: Self.timeout)
                // Closing ends the read waiting on the child, which then reports the failure.
                session.close()
                return .failure(.failed)
            }
            let first = await group.next() ?? .failure(.failed)
            group.cancelAll()
            return first
        }
    }

    /// `initialize` → `initialized` → `account/read` → `account/rateLimits/read`.
    private static func exchange(_ session: any LineSession) async -> Result<SubscriptionUsage, UsageFailure> {
        do {
            try session.send(
                #"{"id":1,"method":"initialize","params":{"clientInfo":{"name":"lastre","title":"Lastre","version":"1"}}}"#)
            guard await response(1, from: session) != nil else { return .failure(.failed) }
            try session.send(#"{"method":"initialized"}"#)
            try session.send(#"{"id":2,"method":"account/read","params":{"refreshToken":false}}"#)
            guard let account = await response(2, from: session) else { return .failure(.failed) }
            switch CodexUsageParser.isChatGPTAccount(account) {
            case .failure(let failure): return .failure(failure)
            case .success(false): return .failure(.noSubscription)
            case .success(true): break
            }
            try session.send(#"{"id":3,"method":"account/rateLimits/read"}"#)
            guard let limits = await response(3, from: session) else { return .failure(.failed) }
            return CodexUsageParser.parse(limits)
        } catch {
            return .failure(.failed)
        }
    }

    /// Reads lines until the response with the given id; notifications and other output are skipped.
    private static func response(_ id: Int, from session: any LineSession) async -> Data? {
        while let line = await session.nextLine() {
            let data = Data(line.utf8)
            guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  (object["id"] as? NSNumber)?.intValue == id else { continue }
            return data
        }
        return nil
    }
}
