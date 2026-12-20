import Foundation
import Testing
@testable import LastreCore

struct ClaudeBinaryLocatorTests {
    @Test func firstExistingCandidateWins() {
        let existing: Set<String> = ["/opt/homebrew/bin/claude", "/usr/local/bin/claude"]
        let locator = ClaudeBinaryLocator(home: "/Users/test", isExecutable: { existing.contains($0) }, runShell: { "/x/claude" })
        #expect(locator.locate()?.path == "/opt/homebrew/bin/claude")
    }

    @Test func nativeInstallComesFirst() {
        let locator = ClaudeBinaryLocator(home: "/Users/test", isExecutable: { _ in true }, runShell: { nil })
        #expect(locator.locate()?.path == "/Users/test/.local/bin/claude")
    }

    @Test func fallsBackToTheShell() {
        let locator = ClaudeBinaryLocator(
            home: "/Users/test", isExecutable: { $0 == "/nvm/bin/claude" }, runShell: { "/nvm/bin/claude\n" }
        )
        #expect(locator.locate()?.path == "/nvm/bin/claude")
    }

    @Test func nilWhenNothingIsFound() {
        let none = ClaudeBinaryLocator(home: "/Users/test", isExecutable: { _ in false }, runShell: { nil })
        #expect(none.locate() == nil)
        let junk = ClaudeBinaryLocator(home: "/Users/test", isExecutable: { _ in false }, runShell: { "claude not found" })
        #expect(junk.locate() == nil)
    }
}
