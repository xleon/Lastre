import Foundation

/// One reading of the Wi-Fi interface.
public struct WiFiSnapshot: Sendable, Equatable {
    public var powerOn: Bool
    /// Signal strength in dBm; 0 when the interface is not associated.
    public var rssi: Int
    /// Noise floor in dBm.
    public var noise: Int
    /// Transmit rate in Mbps.
    public var txRate: Double
    public var channel: Int
    public var band: WiFiBand
    public var width: Int?
    /// `nil` without Location permission, or when the network is hidden.
    public var ssid: String?

    public init(
        powerOn: Bool, rssi: Int, noise: Int, txRate: Double, channel: Int,
        band: WiFiBand, width: Int?, ssid: String?
    ) {
        self.powerOn = powerOn
        self.rssi = rssi
        self.noise = noise
        self.txRate = txRate
        self.channel = channel
        self.band = band
        self.width = width
        self.ssid = ssid
    }

    public var isAssociated: Bool { powerOn && rssi != 0 }
}

public enum WiFiBand: Sendable, Equatable {
    case ghz2_4, ghz5, ghz6, unknown

    /// Maps `CWChannelBand`'s raw value (1 = 2.4 GHz, 2 = 5 GHz, 3 = 6 GHz).
    public init(rawBand: Int) {
        switch rawBand {
        case 1: self = .ghz2_4
        case 2: self = .ghz5
        case 3: self = .ghz6
        default: self = .unknown
        }
    }

    /// Frequency label, the same in every language.
    public var label: String {
        switch self {
        case .ghz2_4: "2.4 GHz"
        case .ghz5: "5 GHz"
        case .ghz6: "6 GHz"
        case .unknown: "—"
        }
    }
}

public enum WiFiChannelWidth {
    /// Maps `CWChannelWidth`'s raw value (1...4) to MHz.
    public static func mhz(rawWidth: Int) -> Int? {
        switch rawWidth {
        case 1: 20
        case 2: 40
        case 3: 80
        case 4: 160
        default: nil
        }
    }
}
