import ComposableArchitecture
import LastreCore

@Reducer
public struct GPUFeature {
    @ObservableState
    public struct State: Equatable {
        /// Latest utilization as a 0...1 fraction. Keeps the last value if a single reading fails.
        public internal(set) var utilization: Double?
        /// Utilization history in percent (0...100), oldest first.
        public internal(set) var history = History<Double>()
        /// `false` once the first reading found no GPU statistics: the section is then hidden.
        public internal(set) var isAvailable = true
        var hasSampled = false

        public init() {}
    }

    public enum Action: Equatable {
        case tick
        case sampled(Double?)
    }

    enum CancelID { case read }

    @Dependency(\.gpu) var gpu

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .tick:
                let gpu = gpu
                return .run { send in
                    await send(.sampled(await gpu.read()))
                }
                .cancellable(id: CancelID.read, cancelInFlight: true)

            case let .sampled(value):
                if !state.hasSampled {
                    state.hasSampled = true
                    state.isAvailable = value != nil
                }
                guard let value else { return .none }
                state.utilization = value
                state.history.append(value * 100)
                return .none
            }
        }
    }
}
