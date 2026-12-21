import ComposableArchitecture
import Foundation
import LastreCore

/// Subscription usage of one agent. Fetched at most every `refreshInterval`, or `retryInterval`
/// after a transient failure. The section only shows when there is data or a transient failure.
@Reducer
public struct SubscriptionUsageFeature {
    @ObservableState
    public struct State: Equatable {
        public let agent: Agent
        public internal(set) var usage: SubscriptionUsage?
        public internal(set) var failure: UsageFailure?
        /// `false` until the first fetch finishes, to tell "loading" from "no data".
        public internal(set) var hasLoaded = false
        var lastAttempt: Date?
        var lastAttemptFailed = false

        public init(agent: Agent) {
            self.agent = agent
        }

        /// The section shows with usage data, or with "No usage data" after a transient failure.
        /// Not installed, no subscription and still loading keep it hidden.
        public var isShown: Bool {
            if let usage, !usage.windows.isEmpty { return true }
            return failure == .failed
        }
    }

    public enum Action: Equatable {
        case tick
        case fetched(Result<SubscriptionUsage, UsageFailure>)
    }

    static let refreshInterval: TimeInterval = 300
    static let retryInterval: TimeInterval = 60

    @Dependency(\.subscriptionUsage) var subscriptionUsage
    @Dependency(\.date.now) var now

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .tick:
                let now = now
                if let last = state.lastAttempt {
                    let interval = state.lastAttemptFailed ? Self.retryInterval : Self.refreshInterval
                    if now.timeIntervalSince(last) < interval { return .none }
                }
                state.lastAttempt = now
                let subscriptionUsage = subscriptionUsage
                let agent = state.agent
                // Not cancellable: cancelling would kill a running read, and the 15 s timeout
                // is shorter than the shortest interval, so reads never overlap.
                return .run { send in
                    await send(.fetched(await subscriptionUsage.fetch(agent)))
                }

            case let .fetched(result):
                state.hasLoaded = true
                switch result {
                case let .success(usage):
                    state.usage = usage
                    state.failure = nil
                    state.lastAttemptFailed = false
                case let .failure(failure):
                    state.failure = failure
                    switch failure {
                    case .failed:
                        // Transient: keep the last data and retry soon.
                        state.lastAttemptFailed = true
                    case .notInstalled, .noSubscription:
                        // Not an error: the section hides. Check again later, in case the user signs in.
                        state.usage = nil
                        state.lastAttemptFailed = false
                    }
                }
                return .none
            }
        }
    }
}
