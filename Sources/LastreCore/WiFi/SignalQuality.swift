import Foundation

/// How good a Wi-Fi signal is, from its RSSI in dBm.
public enum SignalQuality: Sendable, Equatable {
    case excellent, good, fair, weak

    public init(rssi: Int) {
        switch rssi {
        case (-50)...: self = .excellent
        case (-60)...: self = .good
        case (-70)...: self = .fair
        default: self = .weak
        }
    }

    /// Maps −90…−30 dBm to 0…100, clamped.
    public static func percent(rssi: Int) -> Double {
        let clamped = min(max(Double(rssi), -90), -30)
        return (clamped + 90) / 60 * 100
    }
}
