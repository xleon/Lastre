import ComposableArchitecture
import Darwin
import LastreCore

@Reducer
public struct TopAppsFeature {
    public enum Metric: Equatable, Sendable { case cpu, memory }

    /// One row of the top list.
    public struct Row: Equatable, Identifiable, Sendable {
        public var id: pid_t
        public var name: String
        public var bundlePath: String?
        /// Fraction of the whole CPU (every core).
        public var cpu: Double
        public var memory: UInt64
    }

    @ObservableState
    public struct State: Equatable {
        public internal(set) var isExpanded = false
        public internal(set) var metric: Metric = .cpu
        /// The last snapshot: the baseline CPU deltas are computed against.
        var previous: ProcessSnapshot?
        public internal(set) var cpuTop: [Row] = []
        public internal(set) var memoryTop: [Row] = []
        public internal(set) var denied = 0

        public init() {}

        public var rows: [Row] {
            switch metric {
            case .cpu: cpuTop
            case .memory: memoryTop
            }
        }
    }

    public enum Action: Equatable {
        case tick
        case sampled(ProcessSnapshot)
        case setExpanded(Bool)
        case setMetric(Metric)
    }

    enum CancelID { case read }

    static let count = 5

    @Dependency(\.processes) var processes

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .tick:
                guard state.isExpanded else { return .none }
                let processes = processes
                return .run { send in
                    await send(.sampled(await processes.snapshot()))
                }
                .cancellable(id: CancelID.read, cancelInFlight: true)

            case let .sampled(snapshot):
                guard state.isExpanded else { return .none }
                defer { state.previous = snapshot }
                state.denied = snapshot.denied
                guard let previous = state.previous else { return .none }
                let usages = TopApps.compute(
                    previous: previous, current: snapshot,
                    timebase: processes.timebase(), coreCount: processes.coreCount()
                )
                state.cpuTop = rows(usages, by: .cpu)
                state.memoryTop = rows(usages, by: .memory)
                return .none

            case let .setExpanded(isExpanded):
                state.isExpanded = isExpanded
                if !isExpanded {
                    state.previous = nil
                    state.cpuTop = []
                    state.memoryTop = []
                    state.denied = 0
                    return .cancel(id: CancelID.read)
                }
                return .none

            case let .setMetric(metric):
                state.metric = metric
                return .none
            }
        }
    }

    private func rows(_ usages: [AppUsage], by metric: TopApps.Metric) -> [Row] {
        TopApps.top(usages, by: metric, count: Self.count) { processes.identity($0).name }
            .map { usage in
                let identity = processes.identity(usage.id)
                return Row(
                    id: usage.id, name: identity.name, bundlePath: identity.bundlePath,
                    cpu: usage.cpu, memory: usage.memory
                )
            }
    }
}
