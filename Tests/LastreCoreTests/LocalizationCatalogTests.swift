import Foundation
import Testing

/// Enforces the "Copy" rule of docs/DESIGN.md: every string ships in all eight languages.
@Suite struct LocalizationCatalogTests {
    static let languages = ["en", "es", "de", "fr", "ja", "pt-BR", "ru", "zh-Hans"]

    static var catalogURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // LastreCoreTests
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // repo root
            .appendingPathComponent("Sources/Lastre/Resources/Localizable.xcstrings")
    }

    @Test func everyKeyHasAllTranslations() throws {
        let data = try Data(contentsOf: Self.catalogURL)
        let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(root["sourceLanguage"] as? String == "en")
        let strings = try #require(root["strings"] as? [String: Any])
        #expect(!strings.isEmpty)

        for (key, value) in strings {
            let entry = try #require(value as? [String: Any], "entry \(key)")
            let localizations = entry["localizations"] as? [String: Any] ?? [:]
            for language in Self.languages {
                let localization = localizations[language] as? [String: Any]
                var units: [[String: Any]] = []
                if let unit = localization?["stringUnit"] as? [String: Any] {
                    units = [unit]
                } else if let plural = (localization?["variations"] as? [String: Any])?["plural"] as? [String: Any] {
                    // Plural variations: every category must be translated.
                    units = plural.values.compactMap { ($0 as? [String: Any])?["stringUnit"] as? [String: Any] }
                    #expect(units.count == plural.count && plural["other"] != nil, "\(key) [\(language)] has an incomplete plural")
                }
                #expect(!units.isEmpty, "\(key) [\(language)] is missing")
                for unit in units {
                    let text = unit["value"] as? String ?? ""
                    #expect(unit["state"] as? String == "translated", "\(key) [\(language)] is not translated")
                    #expect(!text.isEmpty, "\(key) [\(language)] is empty")
                }
            }
        }
    }
}
