import CoreWLAN
import Foundation

/// Reads the default Wi-Fi interface. Signal, noise, rate and channel need no permission;
/// the SSID is `nil` until the user grants Location access.
public struct WiFiReader: Sendable {
    public init() {}

    /// `nil` when the Mac has no Wi-Fi interface.
    public func read() -> WiFiSnapshot? {
        // Asked on every read so an interface that appears later (a dongle) is picked up.
        guard let interface = CWWiFiClient.shared().interface() else { return nil }
        let channel = interface.wlanChannel()
        return WiFiSnapshot(
            powerOn: interface.powerOn(),
            rssi: interface.rssiValue(),
            noise: interface.noiseMeasurement(),
            txRate: interface.transmitRate(),
            channel: channel?.channelNumber ?? 0,
            band: WiFiBand(rawBand: channel?.channelBand.rawValue ?? 0),
            width: WiFiChannelWidth.mhz(rawWidth: channel?.channelWidth.rawValue ?? 0),
            ssid: interface.ssid()
        )
    }
}
