import Foundation
import Testing
@testable import LastreCore

struct MenuBarPercentTests {
    private let english = Locale(identifier: "en")
    private let space = MenuBarPercent.figureSpace

    @Test func padsShortValuesToThreeDigits() {
        #expect(MenuBarPercent.text(0.05, locale: english) == space + space + "5%")
        #expect(MenuBarPercent.text(0.42, locale: english) == space + "42%")
        #expect(MenuBarPercent.text(1, locale: english) == "100%")
    }

    @Test func roundsBeforeCountingDigits() {
        #expect(MenuBarPercent.text(0.996, locale: english) == "100%")
        #expect(MenuBarPercent.text(0.094, locale: english) == space + space + "9%")
        #expect(MenuBarPercent.text(0.096, locale: english) == space + "10%")
    }

    @Test func clampsOutOfRangeValues() {
        #expect(MenuBarPercent.text(-0.1, locale: english) == space + space + "0%")
        #expect(MenuBarPercent.text(1.3, locale: english) == "100%")
    }

    @Test func keepsTheLocaleFormat() {
        let spanish = MenuBarPercent.text(0.42, locale: Locale(identifier: "es"))
        #expect(spanish.hasPrefix(space + "42"))
        #expect(spanish.hasSuffix("%"))
    }
}
