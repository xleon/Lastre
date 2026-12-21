import Testing
@testable import LastreCore

@Suite struct AppLanguageTests {
    @Test func codesMatchTheCatalogLanguages() {
        #expect(AppLanguage.allCases.compactMap(\.code) == LocalizationCatalogTests.languages)
    }

    @Test func everyLanguageButSystemHasANativeName() {
        for language in AppLanguage.allCases {
            if language == .system {
                #expect(language.nativeName == nil)
            } else {
                #expect(!(language.nativeName ?? "").isEmpty, "\(language)")
            }
        }
    }

    @Test func appleLanguagesToWrite() {
        #expect(AppLanguage.system.appleLanguages == nil)
        #expect(AppLanguage.ptBR.appleLanguages == ["pt-BR"])
        #expect(AppLanguage.ja.appleLanguages == ["ja"])
    }

    @Test(arguments: [
        (nil as [String]?, AppLanguage.system),
        ([], .system),
        (["es"], .es),
        (["es-ES"], .es),
        (["pt-BR"], .ptBR),
        (["pt-PT"], .system),
        (["zh-Hans-CN"], .zhHans),
        (["it"], .system),
        (["ja", "en"], .ja),
    ])
    func readsTheFirstEntry(languages: [String]?, expected: AppLanguage) {
        #expect(AppLanguage(appleLanguages: languages) == expected)
    }
}
