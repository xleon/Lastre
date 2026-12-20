import Foundation

/// Location authorization, reduced to what the SSID needs.
public enum LocationStatus: Sendable, Equatable {
    case notDetermined
    case authorized
    /// Denied, restricted, or Location Services off.
    case denied
}

/// What the "Network" row of the Wi-Fi detail shows.
public enum SSIDDisplay: Sendable, Equatable {
    case name(String)
    /// Authorized, but the interface reports no name.
    case hidden
    case needsPermission
    case denied

    public static func resolve(status: LocationStatus, ssid: String?) -> SSIDDisplay {
        switch status {
        case .notDetermined: .needsPermission
        case .denied: .denied
        case .authorized:
            if let ssid, !ssid.isEmpty { .name(ssid) } else { .hidden }
        }
    }
}
