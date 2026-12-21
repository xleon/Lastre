import ComposableArchitecture
import Foundation
import LastreCore

/// Battery state, read on every tick (the read is cheap). `status` is `nil` without an internal battery.
/// Health (cycles, maximum capacity, condition) changes over days: it is read at launch and then at most hourly.
@Reducer
public struct BatteryFeature {
    @ObservableState
    public struct State: Equatable {
        public internal(set) var status: BatteryStatus?
        public internal(set) var health: BatteryHealth?
        var healthReadAt: Date?
        public internal(set) var isExpanded = false

        public init() {}
    }

    public enum Action: Equatable {
        case tick
        case sampled(BatteryStatus?)
        case healthRead(BatteryHealth?)
        case setExpanded(Bool)
    }

    enum CancelID { case read }

    static let healthRefreshInterval: TimeInterval = 3600

    @Dependency(\.battery) var battery
    @Dependency(\.date.now) var now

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
                guard status != nil,
                      state.healthReadAt.map({ now.timeIntervalSince($0) >= Self.healthRefreshInterval }) ?? true
                else { return .none }
                state.healthReadAt = now
                let battery = battery
                return .run { send in
                    await send(.healthRead(await battery.health()))
                }

            case let .healthRead(health):
                // A one-off failure keeps the last value.
                if let health { state.health = health }
                return .none

            case let .setExpanded(isExpanded):
                state.isExpanded = isExpanded
                return .none
            }
        }
    }
}
