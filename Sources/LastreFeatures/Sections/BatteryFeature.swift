import ComposableArchitecture
import LastreCore

/// Battery state, read on every tick (the read is cheap). `status` is `nil` without an internal battery.
@Reducer
public struct BatteryFeature {
    @ObservableState
    public struct State: Equatable {
        public internal(set) var status: BatteryStatus?

        public init() {}
    }

    public enum Action: Equatable {
        case tick
        case sampled(BatteryStatus?)
    }

    enum CancelID { case read }

    @Dependency(\.battery) var battery

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .tick:
                let battery = battery
                return .run { send in
                    await send(.sampled(await battery.read()))
                }
                .cancellable(id: CancelID.read, cancelInFlight: true)

            case let .sampled(status):
                state.status = status
                return .none
            }
        }
    }
}
