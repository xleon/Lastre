import ComposableArchitecture
import LastreCore

/// Reads the Claude subscription usage through the `claude` CLI.
@DependencyClient
public struct ClaudeUsageClient: Sendable {
    public var fetch: @Sendable () async -> Result<ClaudeUsage, ClaudeUsageFailure> = { .failure(.unavailable) }
}

extension ClaudeUsageClient: DependencyKey {
    public static let liveValue: ClaudeUsageClient = {
        let reader = ClaudeUsageReader()
        return ClaudeUsageClient(fetch: { await Task.detached { await reader.read() }.value })
    }()
}

extension DependencyValues {
    public var claudeUsage: ClaudeUsageClient {
        get { self[ClaudeUsageClient.self] }
        set { self[ClaudeUsageClient.self] = newValue }
    }
}
