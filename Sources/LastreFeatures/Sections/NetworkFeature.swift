import ComposableArchitecture
import Foundation
import LastreCore

/// Download and upload speed, in bytes per second, with the history of both.
@Reducer
public struct NetworkFeature {
    @ObservableState
    public struct State: Equatable {
        /// `nil` until the first delta is available. From the processes if the interfaces don't count it.
        public internal(set) var down: Double?
        /// `nil` until the first delta is available.
        public internal(set) var up: Double?
        public internal(set) var downHistory = History<Double>()
        public internal(set) var upHistory = History<Double>()
        var baseline: NetworkSample?
        var processBaseline: ProcessTraffic?
        var isReadingProcesses = false

        public init() {}
    }

    public enum Action: Equatable {
        case tick
        case sampled(NetworkSample)
        case processesRead(ProcessTraffic?)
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
                state.up = rate.up
                state.upHistory.append(rate.up)
                if let down = rate.down {
                    state.down = down
                    state.downHistory.append(down)
                    return .none
                }
                // A read can outlast the interval: the next one waits for it instead of cancelling it.
                guard !state.isReadingProcesses else { return .none }
                state.isReadingProcesses = true
                let network = network
                return .run { send in
                    await send(.processesRead(await network.processTraffic()))
                }

            case let .processesRead(traffic):
                state.isReadingProcesses = false
                let previous = state.processBaseline
                state.processBaseline = traffic
                guard let previous, let traffic,
                    let down = ProcessTraffic.rate(previous: previous, current: traffic) else {
                    state.down = nil
                    return .none
                }
                state.down = down
                state.downHistory.append(down)
                return .none
            }
        }
    }
}
