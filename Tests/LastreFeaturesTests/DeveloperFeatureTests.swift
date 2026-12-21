import ComposableArchitecture
import Foundation
import LastreCore
import Testing
@testable import LastreFeatures

@MainActor
@Suite struct DeveloperFeatureTests {
    nonisolated static let now = Date(timeIntervalSince1970: 10_000)

    nonisolated static func item(_ id: String, _ bytes: Int64, lock: LockReason? = nil) -> CleanupItem {
        CleanupItem(id: id, name: .verbatim(id), bytes: bytes, lock: lock, actions: [])
    }

    nonisolated static let categories = [
        CleanupCategory(id: "safe", isSafe: true, items: [item("a", 100), item("b", 50, lock: .booted)]),
        CleanupCategory(id: "risky", isSafe: false, items: [item("c", 30)]),
    ]

    nonisolated static func snapshot(at date: Date) -> CleanupSnapshot { CleanupSnapshot(scannedAt: date, categories: categories) }

    // MARK: Developer: open → cache → scan

    @Test func opening_registersSectionsLoadsTheCacheAndScansWhenItIsStale() async {
        let stale = Self.snapshot(at: Self.now.addingTimeInterval(-601))
        let saved = LockIsolated<[String]>([])
        let store = TestStore(initialState: DeveloperFeature.State()) {
            DeveloperFeature()
        } withDependencies: {
            $0.date.now = Self.now
            $0.cleanup.scannerIDs = { ["sims"] }
            $0.cleanup.loadCache = { ["sims": stale] }
            $0.cleanup.scan = { _ in Self.categories }
            $0.cleanup.saveCache = { id, _ in saved.withValue { $0.append(id) } }
        }
        await store.send(.popoverOpened) {
            $0.sections = [CleanupSectionFeature.State(id: "sims")]
            $0.hasLoadedCache = true
        }
        await store.receive(\.cacheLoaded) {
            $0.sections[id: "sims"] = CleanupSectionFeature.State(id: "sims", snapshot: stale)
        }
        await store.receive(\.sections[id: "sims"].refreshIfStale) { $0.sections[id: "sims"]?.isScanning = true }
        await store.receive(\.sections[id: "sims"].scanFinished) {
            $0.sections[id: "sims"]?.isScanning = false
            $0.sections[id: "sims"]?.snapshot = Self.snapshot(at: Self.now)
        }
        #expect(saved.value == ["sims"])
    }

    @Test func aFreshCacheIsNotScannedAgain() async {
        let fresh = Self.snapshot(at: Self.now.addingTimeInterval(-60))
        let store = TestStore(initialState: DeveloperFeature.State()) {
            DeveloperFeature()
        } withDependencies: {
            $0.date.now = Self.now
            $0.cleanup.scannerIDs = { ["sims"] }
            $0.cleanup.loadCache = { ["sims": fresh] }
            // `scan` is unimplemented: scanning would fail the test.
        }
        await store.send(.popoverOpened) {
            $0.sections = [CleanupSectionFeature.State(id: "sims")]
            $0.hasLoadedCache = true
        }
        await store.receive(\.cacheLoaded) {
            $0.sections[id: "sims"] = CleanupSectionFeature.State(id: "sims", snapshot: fresh)
        }
        await store.receive(\.sections[id: "sims"].refreshIfStale)
        #expect(store.state.totalReclaimable == 130)
    }

    @Test func aCachedSnapshotMadeForAnotherFolderIsIgnoredAndScannedAgain() async {
        // Fresh by time, but scanned from another repositories folder.
        let other = CleanupSnapshot(
            scannedAt: Self.now.addingTimeInterval(-60), categories: Self.categories, key: "/old/folder")
        let store = TestStore(initialState: DeveloperFeature.State()) {
            DeveloperFeature()
        } withDependencies: {
            $0.date.now = Self.now
            $0.cleanup.scannerIDs = { ["worktrees"] }
            $0.cleanup.cacheKey = { _ in "/new/folder" }
            $0.cleanup.loadCache = { ["worktrees": other] }
            $0.cleanup.scan = { _ in [] }
            $0.cleanup.saveCache = { _, _ in }
        }
        await store.send(.popoverOpened) {
            $0.sections = [CleanupSectionFeature.State(id: "worktrees")]
            $0.hasLoadedCache = true
        }
        await store.receive(\.cacheLoaded)
        #expect(store.state.sections[id: "worktrees"]?.snapshot == nil)
        await store.receive(\.sections[id: "worktrees"].refreshIfStale) { $0.sections[id: "worktrees"]?.isScanning = true }
        await store.receive(\.sections[id: "worktrees"].scanFinished) {
            $0.sections[id: "worktrees"]?.isScanning = false
            $0.sections[id: "worktrees"]?.snapshot = CleanupSnapshot(scannedAt: Self.now, categories: [], key: "/new/folder")
        }
    }

    @Test func aFreshSnapshotWithTheCurrentKeyIsNotScannedAgain() async {
        var fresh = Self.snapshot(at: Self.now.addingTimeInterval(-60))
        fresh.key = "/folder"
        let store = TestStore(initialState: CleanupSectionFeature.State(id: "worktrees", snapshot: fresh)) {
            CleanupSectionFeature()
        } withDependencies: {
            $0.date.now = Self.now
            $0.cleanup.cacheKey = { _ in "/folder" }
        }
        await store.send(.refreshIfStale)
    }

    @Test func aFreshSnapshotOfAnotherFolderIsScannedOnRefreshIfStale() async {
        var fresh = Self.snapshot(at: Self.now.addingTimeInterval(-60))
        fresh.key = "/old"
        let store = TestStore(initialState: CleanupSectionFeature.State(id: "worktrees", snapshot: fresh)) {
            CleanupSectionFeature()
        } withDependencies: {
            $0.date.now = Self.now
            $0.cleanup.cacheKey = { _ in "/new" }
            $0.cleanup.scan = { _ in [] }
            $0.cleanup.saveCache = { _, _ in }
        }
        await store.send(.refreshIfStale) { $0.isScanning = true }
        await store.receive(\.scanFinished) {
            $0.isScanning = false
            $0.snapshot = CleanupSnapshot(scannedAt: Self.now, categories: [], key: "/new")
            $0.selection = []
        }
    }

    @Test func totalsExcludeLockedItemsAndCountEverySection() {
        var state = DeveloperFeature.State()
        state.sections = [
            CleanupSectionFeature.State(id: "a", snapshot: Self.snapshot(at: Self.now)),
            CleanupSectionFeature.State(id: "b", snapshot: Self.snapshot(at: Self.now)),
        ]
        #expect(state.totalReclaimable == 260)
        #expect(state.sections[id: "a"]?.safeBytes == 100)
        #expect(state.sections[id: "a"]?.totalBytes == 180)
    }

    // MARK: Section: refresh

    @Test func aRefreshCancelsThePreviousScan() async {
        let gate = AsyncStream<Void>.makeStream()
        let calls = LockIsolated(0)
        let store = TestStore(initialState: CleanupSectionFeature.State(id: "s")) {
            CleanupSectionFeature()
        } withDependencies: {
            $0.date.now = Self.now
            $0.cleanup.saveCache = { _, _ in }
            $0.cleanup.scan = { _ in
                let call = calls.withValue { $0 += 1; return $0 }
                if call == 1 {
                    for await _ in gate.stream {}  // hangs until cancelled
                    try Task.checkCancellation()
                }
                return Self.categories
            }
        }
        await store.send(.refresh) { $0.isScanning = true }
        await store.send(.refresh)
        await store.receive(\.scanFinished) {
            $0.isScanning = false
            $0.snapshot = Self.snapshot(at: Self.now)
            $0.selection = ["a"]
        }
        gate.continuation.finish()
        #expect(calls.value == 2)
    }

    @Test func aFailingScanKeepsTheLastSnapshotAndSetsTheError() async {
        let old = Self.snapshot(at: Self.now.addingTimeInterval(-1000))
        let store = TestStore(initialState: CleanupSectionFeature.State(id: "s", snapshot: old)) {
            CleanupSectionFeature()
        } withDependencies: {
            $0.date.now = Self.now
            $0.cleanup.scan = { _ in throw CleanupScanError.toolMissing("git") }
        }
        await store.send(.refreshIfStale) { $0.isScanning = true }
        await store.receive(\.scanFinished) {
            $0.isScanning = false
            $0.error = .toolMissing
        }
        #expect(store.state.snapshot == old)
    }

    // MARK: Section: selection

    @Test func safeUnlockedItemsStartCheckedAndLockedOnesCantBeToggled() async {
        let store = TestStore(initialState: CleanupSectionFeature.State(id: "s", snapshot: Self.snapshot(at: Self.now))) {
            CleanupSectionFeature()
        }
        #expect(store.state.selection == ["a"])
        await store.send(.toggle("b"))  // locked
        await store.send(.toggle("c")) { $0.selection = ["a", "c"] }
        await store.send(.toggle("a")) { $0.selection = ["c"] }
    }

    // MARK: Section: delete

    @Test func confirmingDeletesReportsAndRescansOnlyThatSection() async {
        let clock = TestClock()
        let report = CleanupReport(freed: 100, succeeded: ["a"])
        let store = TestStore(initialState: CleanupSectionFeature.State(id: "s", snapshot: Self.snapshot(at: Self.now))) {
            CleanupSectionFeature()
        } withDependencies: {
            $0.date.now = Self.now
            $0.continuousClock = clock
            $0.cleanup.saveCache = { _, _ in }
            $0.cleanup.clean = { id, categories in
                #expect(id == "s")
                #expect(categories.flatMap(\.items).map(\.id) == ["a"])
                return AsyncStream { continuation in
                    continuation.yield(.progress(CleanupProgress(done: 1, total: 1)))
                    continuation.yield(.finished(report))
                    continuation.finish()
                }
            }
            $0.cleanup.scan = { _ in [CleanupCategory(id: "risky", isSafe: false, items: [Self.item("c", 30)])] }
        }
        await store.send(.cleanTapped(categoryID: nil)) {
            $0.pendingDeletion = PendingDeletion(itemIDs: ["a"], names: [.verbatim("a")], bytes: 100)
        }
        await store.send(.deletionConfirmed) {
            $0.pendingDeletion = nil
            $0.progress = CleanupProgress(done: 0, total: 1)
        }
        await store.receive(\.cleanProgress) { $0.progress = CleanupProgress(done: 1, total: 1) }
        await store.receive(\.cleanFinished) {
            $0.progress = nil
            $0.selection = []
            $0.lastFreed = 100
            $0.isScanning = true
        }
        await store.receive(\.scanFinished) {
            $0.isScanning = false
            $0.snapshot = CleanupSnapshot(
                scannedAt: Self.now, categories: [CleanupCategory(id: "risky", isSafe: false, items: [Self.item("c", 30)])])
        }
        await clock.advance(by: .seconds(4))
        #expect(store.state.lastFreed == 100)
        await clock.advance(by: .seconds(1))
        await store.receive(\.freedNoticeExpired) { $0.lastFreed = nil }
    }

    /// Nothing freed, one item skipped: the row still has something to say, then forgets it.
    @Test func aDeletionThatOnlySkipsIsReported() async {
        let clock = TestClock()
        let store = TestStore(initialState: CleanupSectionFeature.State(id: "s", snapshot: Self.snapshot(at: Self.now))) {
            CleanupSectionFeature()
        } withDependencies: {
            $0.date.now = Self.now
            $0.continuousClock = clock
            $0.cleanup.saveCache = { _, _ in }
            $0.cleanup.clean = { _, _ in
                AsyncStream { continuation in
                    continuation.yield(.finished(CleanupReport(skipped: ["a"])))
                    continuation.finish()
                }
            }
            $0.cleanup.scan = { _ in Self.snapshot(at: Self.now).categories }
        }
        await store.send(.cleanTapped(categoryID: nil)) {
            $0.pendingDeletion = PendingDeletion(itemIDs: ["a"], names: [.verbatim("a")], bytes: 100)
        }
        await store.send(.deletionConfirmed) {
            $0.pendingDeletion = nil
            $0.progress = CleanupProgress(done: 0, total: 1)
        }
        await store.receive(\.cleanFinished) {
            $0.progress = nil
            $0.lastSkippedCount = 1
            $0.isScanning = true
        }
        #expect(store.state.hasDeletionNotice)
        await store.receive(\.scanFinished) { $0.isScanning = false }
        await clock.advance(by: .seconds(5))
        await store.receive(\.freedNoticeExpired) { $0.lastSkippedCount = 0 }
        #expect(!store.state.hasDeletionNotice)
    }

    @Test func cancellingTheDialogDeletesNothing() async {
        let store = TestStore(initialState: CleanupSectionFeature.State(id: "s", snapshot: Self.snapshot(at: Self.now))) {
            CleanupSectionFeature()
        }
        await store.send(.cleanTapped(categoryID: "safe")) {
            $0.pendingDeletion = PendingDeletion(itemIDs: ["a"], names: [.verbatim("a")], bytes: 100)
        }
        await store.send(.deletionCancelled) { $0.pendingDeletion = nil }
    }

    @Test func nothingSelectedOpensNoDialog() async {
        var state = CleanupSectionFeature.State(id: "s", snapshot: Self.snapshot(at: Self.now))
        state.selection = []
        let store = TestStore(initialState: state) { CleanupSectionFeature() }
        await store.send(.cleanTapped(categoryID: nil))
    }

    @Test func aDeletionCancelsTheScanInFlight() async {
        let gate = AsyncStream<Void>.makeStream()
        let calls = LockIsolated(0)
        let wasCancelled = LockIsolated(false)
        let store = TestStore(initialState: CleanupSectionFeature.State(id: "s", snapshot: Self.snapshot(at: Self.now))) {
            CleanupSectionFeature()
        } withDependencies: {
            $0.date.now = Self.now
            $0.continuousClock = TestClock()
            $0.cleanup.saveCache = { _, _ in }
            $0.cleanup.scan = { _ in
                if calls.withValue({ $0 += 1; return $0 }) == 1 {
                    for await _ in gate.stream {}  // returns when the task is cancelled
                    wasCancelled.setValue(Task.isCancelled)
                    throw CancellationError()
                }
                return []
            }
            $0.cleanup.clean = { _, _ in AsyncStream { $0.yield(.finished(CleanupReport())); $0.finish() } }
        }
        store.exhaustivity = .off
        await store.send(.refresh)
        await store.send(.cleanTapped(categoryID: nil))
        await store.send(.deletionConfirmed)
        await store.skipReceivedActions()
        await store.finish()
        #expect(wasCancelled.value)
        gate.continuation.finish()
    }
}
