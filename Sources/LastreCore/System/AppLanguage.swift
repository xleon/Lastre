import Foundation

/// The languages Lastre is localized into, plus "follow the system".
public enum AppLanguage: String, CaseIterable, Sendable, Identifiable {
    case system, en, es, de, fr, ja, ptBR = "pt-BR", ru, zhHans = "zh-Hans"

    public var id: String { rawValue }

    /// The `.lproj` / `AppleLanguages` code; nil for `.system`.
    public var code: String? { self == .system ? nil : rawValue }

    /// The language's name in that language (the same in every UI language, so it isn't in the catalog).
    public var nativeName: String? {
        switch self {
        case .system: nil
        case .en: "English"
        case .es: "Español"
        case .de: "Deutsch"
        case .fr: "Français"
        case .ja: "日本語"
        case .ptBR: "Português (Brasil)"
        case .ru: "Русский"
        case .zhHans: "简体中文"
        }
    }

    /// What goes into the app's `AppleLanguages`: nil removes the key.
    public var appleLanguages: [String]? { code.map { [$0] } }

    /// From the app's own `AppleLanguages` (nil when unset). The first entry decides: an exact code or the
    /// code followed by "-" ("es-ES" is `.es`, "zh-Hans-CN" is `.zhHans`); anything else is `.system`.
    public init(appleLanguages: [String]?) {
        guard let first = appleLanguages?.first else {
            self = .system
            return
        }
        let match = Self.allCases.first { language in
            guard let code = language.code else { return false }
            return first == code || first.hasPrefix(code + "-")
        }
        self = match ?? .system
    }
}
