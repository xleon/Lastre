import Foundation

/// One simulator device as `xcrun simctl list devices -j` reports it.
public struct SimDevice: Sendable, Equatable {
    public var udid: String
    /// The key it is listed under, such as `com.apple.CoreSimulator.SimRuntime.iOS-27-2`.
    public var runtimeID: String
    public var name: String
    /// `Shutdown`, `Booted`, `Shutting Down`, `Creating`…
    public var state: String
    public var isAvailable: Bool

    public init(udid: String, runtimeID: String, name: String, state: String, isAvailable: Bool) {
        self.udid = udid
        self.runtimeID = runtimeID
        self.name = name
        self.state = state
        self.isAvailable = isAvailable
    }

    /// Only a `Shutdown` device is safe to touch; any other state counts as in use.
    public var isShutdown: Bool { state == "Shutdown" }
}

public enum SimctlDevices {
    private struct Listing: Decodable {
        struct Device: Decodable {
            var udid: String
            var name: String
            var state: String
            var isAvailable: Bool?
        }
        var devices: [String: [Device]]
    }

    /// The devices of `simctl list devices -j`, sorted by name and then UDID so scans are stable.
    /// Throws if the JSON isn't what `simctl` prints.
    public static func parse(_ data: Data) throws -> [SimDevice] {
        let listing = try JSONDecoder().decode(Listing.self, from: data)
        let devices = listing.devices.flatMap { runtimeID, devices in
            devices.map {
                SimDevice(
                    udid: $0.udid, runtimeID: runtimeID, name: $0.name, state: $0.state,
                    // Without the key, treat the device as available: `delete unavailable` would
                    // decide for itself, and nothing here depends on it.
                    isAvailable: $0.isAvailable ?? true)
            }
        }
        return devices.sorted { ($0.name, $0.udid) < ($1.name, $1.udid) }
    }
}
