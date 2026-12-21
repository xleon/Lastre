import Foundation
import Testing
@testable import LastreCore

struct BinaryLocatorTests {
    private func makeLocator(
        home: String, isExecutable: @escaping @Sendable (String) -> Bool, runShell: @escaping @Sendable (String) -> String?
    ) -> BinaryLocator {
        BinaryLocator(
            name: "claude",
            candidates: ["~/.local/bin/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude", "~/.claude/local/claude"],
            home: home, isExecutable: isExecutable, runShell: runShell
        )
    }

    @Test func firstExistingCandidateWins() {
        let existing: Set<String> = ["/opt/homebrew/bin/claude", "/usr/local/bin/claude"]
        let locator = makeLocator(home: "/Users/test", isExecutable: { existing.contains($0) }, runShell: { _ in "/x/claude" })
        #expect(locator.locate()?.path == "/opt/homebrew/bin/claude")
    }

    @Test func nativeInstallComesFirst() {
        let locator = makeLocator(home: "/Users/test", isExecutable: { _ in true }, runShell: { _ in nil })
        #expect(locator.locate()?.path == "/Users/test/.local/bin/claude")
    }

    @Test func fallsBackToTheShell() {
        let locator = makeLocator(
            home: "/Users/test", isExecutable: { $0 == "/nvm/bin/claude" }, runShell: { _ in "/nvm/bin/claude\n" }
        )
        #expect(locator.locate()?.path == "/nvm/bin/claude")
    }

    @Test func asksTheShellForItsOwnName() {
        final class Asked: @unchecked Sendable { var name: String? }
        let asked = Asked()
        let locator = BinaryLocator(
            name: "codex", candidates: [], home: "/h", isExecutable: { _ in false },
            runShell: { name in asked.name = name; return nil }
        )
        #expect(locator.locate() == nil)
        #expect(asked.name == "codex")
    }

    @Test func nilWhenNothingIsFound() {
        let none = makeLocator(home: "/Users/test", isExecutable: { _ in false }, runShell: { _ in nil })
        #expect(none.locate() == nil)
        let junk = makeLocator(home: "/Users/test", isExecutable: { _ in false }, runShell: { _ in "claude not found" })
        #expect(junk.locate() == nil)
    }
}
