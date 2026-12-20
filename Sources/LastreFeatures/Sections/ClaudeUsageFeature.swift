import ComposableArchitecture
import Foundation
import LastreCore

/// Claude subscription usage. Fetched at most every `refreshInterval`, or `retryInterval` after a failure.
@Reducer
public struct ClaudeUsageFeature {
    @ObservableState
    public struct State: Equatable {
        public internal(set) var usage: ClaudeUsage?
        public internal(set) var failure: ClaudeUsageFailure?
        /// `false` until the first fetch finishes, to tell "loading" from "no data".
        public internal(set) var hasLoaded = false
        var lastAttempt: Date?
        var lastAttemptFailed = false

        public init() {}
    }

    public enum Action: Equatable {
        case tick
        case fetched(Result<ClaudeUsage, ClaudeUsageFailure>)
    }

    static let refreshInterval: TimeInterval = 300
    static let retryInterval: TimeInterval = 60

    @Dependency(\.claudeUsage) var claudeUsage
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
                let claudeUsage = claudeUsage
                // Not cancellable: cancelling would kill a running read, and the 15 s timeout
                // is shorter than the shortest interval, so reads never overlap.
                return .run { send in
                    await send(.fetched(await claudeUsage.fetch()))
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
                    state.lastAttemptFailed = true
                }
                return .none
            }
        }
    }
}
