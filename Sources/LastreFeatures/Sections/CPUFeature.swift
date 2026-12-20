import ComposableArchitecture
import LastreCore

/// CPU usage, also sampled while the popover is closed to feed the menu bar icon.
@Reducer
public struct CPUFeature {
    @ObservableState
    public struct State: Equatable {
        /// The previous tick counters. Usage is the difference between two readings.
        public internal(set) var baseline: [CPUTicks]?
        public internal(set) var usage: CPUUsage?
        public internal(set) var load: LoadAverage?
        /// Total usage in percent (0...100), oldest first.
        public internal(set) var history = History<Double>()
        /// The kind of each logical CPU, read once.
        public internal(set) var cores: [CoreKind]?
        public internal(set) var isExpanded = false

        public init() {}
    }

    public enum Action: Equatable {
        case tick
        case sampled(CPUSample, cores: [CoreKind]?)
        case setExpanded(Bool)
    }

    enum CancelID { case read }

    @Dependency(\.cpu) var cpu

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .tick:
                let cpu = cpu
                let needsTopology = state.cores == nil
                return .run { send in
                    let sample = await cpu.read()
                    let cores = needsTopology ? await cpu.topology() : nil
                    await send(.sampled(sample, cores: cores))
                }
                .cancellable(id: CancelID.read, cancelInFlight: true)

            case let .sampled(sample, cores):
                if let cores, !cores.isEmpty { state.cores = cores }
                state.load = sample.load
                guard let baseline = state.baseline else {
                    state.baseline = sample.ticks.isEmpty ? nil : sample.ticks
                    return .none
                }
                guard let usage = CPUUsage.compute(previous: baseline, current: sample.ticks) else {
                    // The core count changed or nothing was read: start over from this reading.
                    state.baseline = sample.ticks.isEmpty ? nil : sample.ticks
                    return .none
                }
                state.baseline = sample.ticks
                state.usage = usage
                state.history.append(usage.total * 100)
                return .none

            case let .setExpanded(isExpanded):
                state.isExpanded = isExpanded
                return .none
            }
        }
    }
}
