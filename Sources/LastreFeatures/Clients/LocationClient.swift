import ComposableArchitecture
import CoreLocation
import LastreCore

/// Location authorization, used only so CoreWLAN reveals the SSID.
public struct LocationClient: Sendable {
    public var status: @Sendable () async -> LocationStatus
    /// Asks for authorization. The system dialog appears only while the status is not determined.
    public var request: @Sendable () async -> Void

    public init(
        status: @escaping @Sendable () async -> LocationStatus,
        request: @escaping @Sendable () async -> Void
    ) {
        self.status = status
        self.request = request
    }
}

/// Keeps one `CLLocationManager` alive for the whole run: if it were released, the pending
/// authorization request would be cancelled with it.
@MainActor
private final class LocationManagerHolder {
    static let shared = LocationManagerHolder()
    private let manager = CLLocationManager()

    var status: LocationStatus {
        switch manager.authorizationStatus {
        case .notDetermined: .notDetermined
        case .restricted, .denied: .denied
        default: .authorized
        }
    }

    func request() { manager.requestWhenInUseAuthorization() }
}

extension LocationClient: DependencyKey {
    public static let liveValue = LocationClient(
        status: { await LocationManagerHolder.shared.status },
        request: { await LocationManagerHolder.shared.request() }
    )

    public static let testValue = LocationClient(
        status: unimplemented("LocationClient.status", placeholder: .notDetermined),
        request: unimplemented("LocationClient.request")
    )
}

extension DependencyValues {
    public var location: LocationClient {
        get { self[LocationClient.self] }
        set { self[LocationClient.self] = newValue }
    }
}
