import ComposableArchitecture
import LastreCore

/// Read and write speed of the physical disks, with the history of both.
@Reducer
public struct DiskFeature {
    @ObservableState
    public struct State: Equatable {
        /// `nil` until the first delta is available.
        public internal(set) var rate: DiskRate?
        public internal(set) var readHistory = History<Double>()
        public internal(set) var writeHistory = History<Double>()
        var baseline: DiskSample?

        public init() {}
    }

    public enum Action: Equatable {
        case tick
        case sampled(DiskSample)
    }

    enum CancelID { case read }

    @Dependency(\.disk) var disk

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .tick:
                let disk = disk
                return .run { send in
                    await send(.sampled(await disk.sample()))
                }
                .cancellable(id: CancelID.read, cancelInFlight: true)

            case let .sampled(sample):
                let previous = state.baseline
                state.baseline = sample
                // Without a physical disk (some virtual machines) there is nothing to show.
                state.rate = sample.disks.isEmpty ? nil : previous.flatMap { DiskRate.compute(previous: $0, current: sample) }
                if let rate = state.rate {
                    state.readHistory.append(rate.read)
                    state.writeHistory.append(rate.written)
                }
                return .none
            }
        }
    }
}
