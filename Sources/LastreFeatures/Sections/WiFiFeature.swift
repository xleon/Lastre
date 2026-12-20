import ComposableArchitecture
import LastreCore

/// Wi-Fi signal, its history and the detail of the connection.
@Reducer
public struct WiFiFeature {
    @ObservableState
    public struct State: Equatable {
        public internal(set) var snapshot: WiFiSnapshot?
        /// `false` when the Mac has no Wi-Fi interface: the section isn't drawn.
        public internal(set) var hasInterface = true
        /// Signal quality in percent (0...100), oldest first; only while associated.
        public internal(set) var history = History<Double>()
        public internal(set) var location: LocationStatus = .notDetermined
        public internal(set) var isExpanded = false

        public init() {}

        public var ssid: SSIDDisplay { .resolve(status: location, ssid: snapshot?.ssid) }
    }

    public enum Action: Equatable {
        case tick
        case sampled(WiFiSnapshot?, LocationStatus)
        case setExpanded(Bool)
        case showNetworkNameTapped
    }

    enum CancelID { case read }

    @Dependency(\.wifi) var wifi
    @Dependency(\.location) var location

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .tick:
                let wifi = wifi
                let location = location
                return .run { send in
                    await send(.sampled(await wifi.read(), await location.status()))
                }
                .cancellable(id: CancelID.read, cancelInFlight: true)

            case let .sampled(snapshot, location):
                state.snapshot = snapshot
                state.hasInterface = snapshot != nil
                state.location = location
                if let snapshot, snapshot.isAssociated {
                    state.history.append(SignalQuality.percent(rssi: snapshot.rssi))
                }
                return .none

            case let .setExpanded(isExpanded):
                state.isExpanded = isExpanded
                return .none

            case .showNetworkNameTapped:
                let location = location
                return .run { _ in await location.request() }
            }
        }
    }
}
