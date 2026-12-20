import ComposableArchitecture
import LastreCore

/// "Power and temperatures", collapsed by default. It reads sensors only while it is expanded.
@Reducer
public struct PowerFeature {
    @ObservableState
    public struct State: Equatable {
        public internal(set) var isExpanded = false
        public internal(set) var chip: TemperatureStat?
        public internal(set) var gpu: TemperatureStat?
        public internal(set) var fans: [Fan] = []
        /// `false` once the first sample found nothing to show: the section is then hidden.
        public internal(set) var hasData = true
        var hasSampled = false

        public init() {}
    }

    public enum Action: Equatable {
        case tick
        case sampled(TemperatureSummary, [Fan])
        case setExpanded(Bool)
    }

    enum CancelID { case read }

    @Dependency(\.sensors) var sensors

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .tick:
                guard state.isExpanded, state.hasData else { return .none }
                let sensors = sensors
                return .run { send in
                    async let temperatures = sensors.temperatures()
                    async let fans = sensors.fans()
                    await send(.sampled(TemperatureSummary.compute(await temperatures), await fans))
                }
                .cancellable(id: CancelID.read, cancelInFlight: true)

            case let .sampled(summary, fans):
                if !state.hasSampled {
                    state.hasSampled = true
                    state.hasData = summary.chip != nil || summary.gpu != nil || !fans.isEmpty
                }
                state.chip = summary.chip
                state.gpu = summary.gpu
                state.fans = fans
                return .none

            case let .setExpanded(isExpanded):
                state.isExpanded = isExpanded
                // Read now instead of waiting for the next tick.
                return isExpanded ? .send(.tick) : .cancel(id: CancelID.read)
            }
        }
    }
}
