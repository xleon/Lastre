import ComposableArchitecture
import LastreCore

/// "Power and temperatures", collapsed by default. It reads sensors and energy counters only while it is expanded.
@Reducer
public struct PowerFeature {
    @ObservableState
    public struct State: Equatable {
        public internal(set) var isExpanded = false
        public internal(set) var chip: TemperatureStat?
        public internal(set) var gpu: TemperatureStat?
        public internal(set) var fans: [Fan] = []
        /// Total system power in watts (SMC `PSTR`).
        public internal(set) var system: Double?
        /// Watts per component, only for the channels whose counter has ever changed.
        public internal(set) var components: [PowerComponent] = []
        var energyBaseline: EnergySample?
        /// Energy channels seen moving during this session. Kept across collapses.
        var liveChannels: Set<String> = []
        /// `false` once the first sample found nothing to show: the section is then hidden.
        public internal(set) var hasData = true
        var hasSampled = false
        var hasSampledPower = false
        var hasEvaluated = false

        public init() {}
    }

    public enum Action: Equatable {
        case tick
        case sampled(TemperatureSummary, [Fan])
        case powerSampled(system: Double?, energy: EnergySample?)
        case setExpanded(Bool)
    }

    enum CancelID { case read }

    @Dependency(\.sensors) var sensors
    @Dependency(\.energy) var energy

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .tick:
                guard state.isExpanded, state.hasData else { return .none }
                let sensors = sensors
                let energy = energy
                return .run { send in
                    async let temperatures = sensors.temperatures()
                    async let fans = sensors.fans()
                    await send(.sampled(TemperatureSummary.compute(await temperatures), await fans))
                    async let system = sensors.systemPower()
                    async let sample = energy.sample()
                    await send(.powerSampled(system: await system, energy: await sample))
                }
                .cancellable(id: CancelID.read, cancelInFlight: true)

            case let .sampled(summary, fans):
                state.hasSampled = true
                state.chip = summary.chip
                state.gpu = summary.gpu
                state.fans = fans
                state.evaluateFirstSample()
                return .none

            case let .powerSampled(system, sample):
                state.hasSampledPower = true
                state.system = system
                if let sample {
                    if let previous = state.energyBaseline,
                        let result = PowerSummary.compute(previous: previous, current: sample, alive: state.liveChannels)
                    {
                        state.components = result.components
                        state.liveChannels = result.alive
                    } else {
                        // First sample, or a gap too long to average over: only a new baseline.
                        state.components = []
                    }
                    state.energyBaseline = sample
                }
                state.evaluateFirstSample()
                return .none

            case let .setExpanded(isExpanded):
                state.isExpanded = isExpanded
                if isExpanded {
                    // Read now instead of waiting for the next tick.
                    return .send(.tick)
                }
                // While collapsed nothing reads, so the next Δt would span minutes: start from a new baseline.
                state.energyBaseline = nil
                state.components = []
                return .cancel(id: CancelID.read)
            }
        }
    }
}

extension PowerFeature.State {
    /// Once temperatures and power have both been read, hide the section for good if neither found anything.
    fileprivate mutating func evaluateFirstSample() {
        guard hasSampled, hasSampledPower, !hasEvaluated else { return }
        hasEvaluated = true
        hasData = chip != nil || gpu != nil || !fans.isEmpty || system != nil || !components.isEmpty
    }
}
