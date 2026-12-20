import ComposableArchitecture
import LastreCore

@Reducer
public struct MemoryFeature {
    @ObservableState
    public struct State: Equatable {
        public internal(set) var stats: MemoryStats?
        public internal(set) var pressure: MemoryPressure?
        /// Used memory as a 0–100 percentage.
        public internal(set) var history = History<Double>()
        public internal(set) var isExpanded = false

        public init() {}
    }

    public enum Action: Equatable {
        case tick
        case sampled(MemorySnapshot?)
        case setExpanded(Bool)
    }

    enum CancelID { case read }

    @Dependency(\.memory) var memory

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .tick:
                let memory = memory
                return .run { send in
                    await send(.sampled(await memory.read()))
                }
                .cancellable(id: CancelID.read, cancelInFlight: true)

            case let .sampled(snapshot):
                guard let snapshot else { return .none }
                state.stats = snapshot.stats
                state.pressure = snapshot.pressure
                state.history.append(snapshot.stats.usedPercent)
                return .none

            case let .setExpanded(isExpanded):
                state.isExpanded = isExpanded
                return .none
            }
        }
    }
}
