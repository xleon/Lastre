import ComposableArchitecture
import CoreFoundation
import Foundation
import LastreCore

/// Reads and writes the app's own `AppleLanguages` preference, the one System Settings › General ›
/// Language & Region › Applications writes. It applies on the next launch.
@DependencyClient
public struct LanguageClient: Sendable {
    /// The language the app's own `AppleLanguages` asks for (`.system` when unset).
    public var current: @Sendable () -> AppLanguage = { .system }
    public var set: @Sendable (AppLanguage) -> Void
}

extension LanguageClient: DependencyKey {
    public static let liveValue = LanguageClient(
        current: {
            // `UserDefaults.standard` mixes in the global domain; this reads only the app's own.
            let value = CFPreferencesCopyValue(
                "AppleLanguages" as CFString,
                kCFPreferencesCurrentApplication,
                kCFPreferencesCurrentUser,
                kCFPreferencesAnyHost
            )
            return AppLanguage(appleLanguages: value as? [String])
        },
        set: { language in
            if let languages = language.appleLanguages {
                UserDefaults.standard.set(languages, forKey: "AppleLanguages")
            } else {
                UserDefaults.standard.removeObject(forKey: "AppleLanguages")
            }
        }
    )
}

extension DependencyValues {
    public var language: LanguageClient {
        get { self[LanguageClient.self] }
        set { self[LanguageClient.self] = newValue }
    }
}
