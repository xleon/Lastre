import Foundation

/// Names derived from a runtime identifier such as `com.apple.CoreSimulator.SimRuntime.iOS-27-2-iPhone19-4`.
public enum RuntimeName {
    /// The platform of the identifier (`iOS`, `watchOS`, `xrOS`…).
    public static func platform(of identifier: String) -> String {
        segments(of: identifier).first ?? identifier
    }

    /// The platform and the digits up to the first non-digit segment: `iOS 27.2`, also for
    /// `…iOS-27-2-iPhone19-4`. The script prints the device suffix too ("iOS 27.2.iPhone19.4").
    public static func pretty(_ identifier: String) -> String {
        let parts = segments(of: identifier)
        guard let platform = parts.first else { return identifier }
        let version = parts.dropFirst().prefix { !$0.isEmpty && $0.allSatisfy(\.isNumber) }
        return version.isEmpty ? platform : platform + " " + version.joined(separator: ".")
    }

    /// The part after the version digits (`iPhone19-4`), or nil for a plain runtime.
    public static func variant(of identifier: String) -> String? {
        let parts = segments(of: identifier).dropFirst()
        let rest = parts.drop { !$0.isEmpty && $0.allSatisfy(\.isNumber) }
        return rest.isEmpty ? nil : rest.joined(separator: "-")
    }

    /// Whether a device listed under `deviceRuntimeID` runs `runtimeIdentifier`. A per-device
    /// runtime (`iOS-27-2-iPhone19-4`) builds on the base one (`iOS-27-2`), so it counts as using it.
    static func device(_ deviceRuntimeID: String, uses runtimeIdentifier: String) -> Bool {
        deviceRuntimeID == runtimeIdentifier || deviceRuntimeID.hasPrefix(runtimeIdentifier + "-")
    }

    private static func segments(of identifier: String) -> [String] {
        let last = identifier.split(separator: ".", omittingEmptySubsequences: false).last.map(String.init) ?? identifier
        return last.split(separator: "-", omittingEmptySubsequences: false).map(String.init)
    }
}
