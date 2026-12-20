import ComposableArchitecture
import Foundation
import LastreCore

/// Storage usage of the startup volume. Re-read at most every `minimumInterval`.
@Reducer
public struct StorageFeature {
    @ObservableState
    public struct State: Equatable {
        public internal(set) var usage: StorageUsage?
        var lastRead: Date?

        public init() {}
    }

    public enum Action: Equatable {
        case tick
        case sampled(StorageUsage?)
    }

    enum CancelID { case read }

    static let minimumInterval: TimeInterval = 30

    @Dependency(\.storage) var storage
    @Dependency(\.date.now) var now

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .tick:
                let now = now
                if let lastRead = state.lastRead, now.timeIntervalSince(lastRead) < Self.minimumInterval {
                    return .none
                }
                state.lastRead = now
                let storage = storage
                return .run { send in
                    await send(.sampled(await storage.read()))
                }
                .cancellable(id: CancelID.read, cancelInFlight: true)

            case let .sampled(usage):
                if let usage { state.usage = usage }
                return .none
            }
        }
    }
}
