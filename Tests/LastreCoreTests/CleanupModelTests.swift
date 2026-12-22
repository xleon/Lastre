import Foundation
import Testing
@testable import LastreCore

@Suite struct CleanupModelTests {
    static func item(_ id: String, _ bytes: Int64, lock: LockReason? = nil) -> CleanupItem {
        CleanupItem(id: id, name: .verbatim(id), bytes: bytes, lock: lock, actions: [])
    }

    @Test func totalsExcludeLockedItems() {
        let category = CleanupCategory(id: "a", isSafe: true, items: [
            Self.item("1", 100), Self.item("2", 50, lock: .booted), Self.item("3", 25),
        ])
        #expect(category.reclaimableBytes == 125)
        #expect(category.safeBytes == 125)
        #expect(category.defaultSelection == ["1", "3"])
    }

    @Test func riskyCategoriesCountAsReclaimableButNotSafeAndStartUnchecked() {
        let risky = CleanupCategory(id: "b", isSafe: false, items: [Self.item("1", 80)])
        let safe = CleanupCategory(id: "a", isSafe: true, items: [Self.item("2", 20)])
        #expect(risky.reclaimableBytes == 80)
        #expect(risky.safeBytes == 0)
        #expect(risky.defaultSelection.isEmpty)
        #expect([risky, safe].reclaimableBytes == 100)
        #expect([risky, safe].safeBytes == 20)
    }

    @Test func xcodeLocksOnlySensitiveCategoriesAndKeepsOtherReasons() {
        let sensitive = CleanupCategory(id: "s", isSafe: true, xcodeSensitive: true, items: [
            Self.item("1", 10), Self.item("2", 10, lock: .booted),
        ])
        let locked = sensitive.locking(xcodeRunning: true)
        #expect(locked.items.map(\.lock) == [.xcodeRunning, .booted])
        #expect(locked.reclaimableBytes == 0)
        #expect(sensitive.locking(xcodeRunning: false) == sensitive)

        let plain = CleanupCategory(id: "p", isSafe: true, items: [Self.item("1", 10)])
        #expect(plain.locking(xcodeRunning: true) == plain)
    }

    @Test func itemsSurviveACodableRoundTrip() throws {
        let item = CleanupItem(
            id: "x", name: .localized(key: "k", count: 3), detail: ["a"], date: Date(timeIntervalSince1970: 100),
            bytes: 9, lock: .gitLocked("reason"),
            actions: [.emptyDirectory(URL(filePath: "/a")), .simctl(["delete", "u"]),
                      .gitWorktreeRemove(repo: URL(filePath: "/r"), path: URL(filePath: "/p")),
                      .removeBuildFolder(repo: URL(filePath: "/r"), path: URL(filePath: "/r/target")),
                      .toolCommand(.brewCleanup)])
        let data = try JSONEncoder().encode(item)
        #expect(try JSONDecoder().decode(CleanupItem.self, from: data) == item)
    }

    @Test func emulatorRunningSurvivesACodableRoundTrip() throws {
        let item = Self.item("1", 10, lock: .emulatorRunning)
        let data = try JSONEncoder().encode(item)
        #expect(try JSONDecoder().decode(CleanupItem.self, from: data) == item)
    }
}
