import ComposableArchitecture
import Foundation
import LastreCore

/// Download and upload speed, in bytes per second, with the history of both.
@Reducer
public struct NetworkFeature {
    @ObservableState
    public struct State: Equatable {
        /// `nil` until the first delta is available, or if the system doesn't count received bytes.
        public internal(set) var down: Double?
        /// `nil` until the first delta is available.
        public internal(set) var up: Double?
        public internal(set) var downHistory = History<Double>()
        public internal(set) var upHistory = History<Double>()
        var baseline: NetworkSample?

        public init() {}
    }

    public enum Action: Equatable {
        case tick
        case sampled(NetworkSample)
    }

    enum CancelID { case read }

    @Dependency(\.network) var network

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .tick:
                let network = network
                return .run { send in
                    await send(.sampled(await network.sample()))
                }
                .cancellable(id: CancelID.read, cancelInFlight: true)

            case let .sampled(sample):
                let previous = state.baseline
                state.baseline = sample
                guard let previous else { return .none }
                let seconds = Double(sample.uptimeNanos &- previous.uptimeNanos) / 1e9
                guard let rate = NetworkRate.compute(
                    previous: previous.counters, current: sample.counters, elapsed: seconds
                ) else {
                    state.down = nil
                    state.up = nil
                    return .none
                }
                state.down = rate.down
                state.up = rate.up
                if let down = rate.down { state.downHistory.append(down) }
                state.upHistory.append(rate.up)
                return .none
            }
        }
    }
}
