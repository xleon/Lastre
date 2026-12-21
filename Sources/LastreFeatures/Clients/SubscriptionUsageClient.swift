import ComposableArchitecture
import LastreCore

/// Reads an agent's subscription usage through its CLI.
@DependencyClient
public struct SubscriptionUsageClient: Sendable {
    public var fetch: @Sendable (Agent) async -> Result<SubscriptionUsage, UsageFailure> = { _ in .failure(.noSubscription) }
}

extension SubscriptionUsageClient: DependencyKey {
    public static let liveValue: SubscriptionUsageClient = {
        let claude = ClaudeUsageReader()
        let codex = CodexUsageReader()
        return SubscriptionUsageClient(fetch: { agent in
            await Task.detached {
                switch agent {
                case .claude: await claude.read()
                case .codex: await codex.read()
                }
            }.value
        })
    }()
}

extension DependencyValues {
    public var subscriptionUsage: SubscriptionUsageClient {
        get { self[SubscriptionUsageClient.self] }
        set { self[SubscriptionUsageClient.self] = newValue }
    }
}
