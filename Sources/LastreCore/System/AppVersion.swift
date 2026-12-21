import Foundation

/// Reads the app's marketing version from a bundle's Info.plist.
public enum AppVersion {
    /// `CFBundleShortVersionString` from `info`, or `nil` when the key is missing or empty
    /// (for example when running with `swift run`, which has no bundle).
    public static func shortVersion(from info: [String: Any]?) -> String? {
        guard let version = info?["CFBundleShortVersionString"] as? String, !version.isEmpty else {
            return nil
        }
        return version
    }
}
