import IOKit.ps

public enum BatteryState: Sendable, Equatable {
    case charging, pluggedIn, onBattery
}

/// Charge level and power state of the internal battery.
public struct BatteryStatus: Sendable, Equatable {
    /// Charge as a 0...1 fraction.
    public let level: Double
    public let state: BatteryState

    public init(level: Double, state: BatteryState) {
        self.level = level
        self.state = state
    }

    /// Whole percent, 0...100.
    public var percent: Int { Int((level * 100).rounded()) }

    /// Charge below which the battery is shown in red.
    public static let lowThreshold = 0.20

    public var isLow: Bool { level < Self.lowThreshold }

    /// SF Symbol for the level (`battery.0`, `.25`, `.50`, `.75`, `.100`), with a bolt while charging.
    public var symbolName: String {
        if state == .charging { return "battery.100.bolt" }
        switch percent {
        case ..<13: return "battery.0"
        case ..<38: return "battery.25"
        case ..<63: return "battery.50"
        case ..<88: return "battery.75"
        default: return "battery.100"
        }
    }

    /// Parses power source descriptions (as returned by `IOPSGetPowerSourceDescription`).
    /// Takes the first `InternalBattery`; returns `nil` without one (desktop Mac, UPS only) or without capacities.
    public static func parse(_ descriptions: [[String: Any]]) -> BatteryStatus? {
        guard
            let source = descriptions.first(where: { $0[kIOPSTypeKey] as? String == kIOPSInternalBatteryType }),
            let current = source[kIOPSCurrentCapacityKey] as? Int,
            let maximum = source[kIOPSMaxCapacityKey] as? Int,
            maximum > 0
        else { return nil }
        let level = min(max(Double(current) / Double(maximum), 0), 1)
        let onAC = source[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
        let isCharging = source[kIOPSIsChargingKey] as? Bool ?? false
        let state: BatteryState = onAC ? (isCharging ? .charging : .pluggedIn) : .onBattery
        return BatteryStatus(level: level, state: state)
    }
}
