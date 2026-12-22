import ComposableArchitecture
import Foundation
import LastreCore
import Testing
@testable import LastreFeatures

/// A fresh `UserDefaults`, so each test starts from the default settings.
func makeDefaults() -> UserDefaults {
    UserDefaults(suiteName: "lastre-tests-\(UUID().uuidString)")!
}

@MainActor
@Suite struct AppFeatureTests {
    private func makeStore(
        clock: TestClock<Duration>,
        defaults: UserDefaults = makeDefaults(),
        thermal: ThermalClient = ThermalClient(current: { .nominal }, changes: { AsyncStream { $0.finish() } })
    ) -> TestStoreOf<AppFeature> {
        let state = withDependencies { $0.defaultAppStorage = defaults } operation: { AppFeature.State() }
        let store = TestStore(initialState: state) {
            AppFeature()
        } withDependencies: {
            $0.defaultAppStorage = defaults
            $0.continuousClock = clock
            $0.thermal = thermal
            $0.date.now = Date(timeIntervalSince1970: 0)
            $0.cpu.read = { CPUSample(ticks: [], load: LoadAverage(one: 0, five: 0, fifteen: 0)) }
            $0.cpu.topology = { [] }
            $0.gpu.read = { nil }
            $0.network.sample = { NetworkSample(counters: [], uptimeNanos: 0) }
            $0.wifi.read = { nil }
            $0.location.status = { .notDetermined }
            $0.memory.read = { nil }
            $0.storage.read = { nil }
            $0.disk.sample = { DiskSample(disks: [:], uptimeNanos: 0) }
            $0.battery.read = { nil }
            $0.battery.health = { nil }
            $0.cleanup.scannerIDs = { [] }
            $0.cleanup.loadCache = { [:] }
            $0.subscriptionUsage.fetch = { _ in .failure(.noSubscription) }
        }
        store.exhaustivity = .off
        return store
    }

    @Test(arguments: [WorktreesScanner.scannerID, BuildFoldersScanner.scannerID])
    func choosingARepositoriesFolderScansItsRowsAgain(id: String) async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let scans = LockIsolated(0)
        let store = makeStore(clock: TestClock())
        store.dependencies.cleanup.scannerIDs = { [id] }
        store.dependencies.cleanup.scan = { _ in scans.withValue { $0 += 1 }; return [] }
        store.dependencies.cleanup.saveCache = { _, _ in }

        // Without registered sections (the popover never opened) there is nothing to refresh.
        await store.send(.settings(.reposFolderChosen(folder)))
        #expect(scans.value == 0)

        await store.send(.developer(.popoverOpened))
        await store.skipReceivedActions()
        let before = scans.value
        await store.send(.settings(.reposFolderChosen(folder)))
        await store.receive(\.developer.sections[id: id].refresh)
        await store.skipReceivedActions()
        #expect(scans.value == before + 1)
    }

    @Test func ticksImmediatelyAndEveryIntervalWhileOpen() async {
        let clock = TestClock()
        let store = makeStore(clock: clock)
        await store.send(.appLaunched)
        await store.send(.popoverVisibilityChanged(true)) { $0.isPopoverOpen = true }
        await store.receive(\.tick)
        await store.receive(\.gpu.tick)
        await clock.advance(by: .seconds(2))
        await store.receive(\.tick)
        await store.receive(\.memory.tick)
        await clock.advance(by: .seconds(2))
        await store.receive(\.tick)
        await store.send(.popoverVisibilityChanged(false)) { $0.isPopoverOpen = false }
        await store.skipReceivedActions(strict: false)
    }

    @Test func openingThePopoverRefreshesTheDevelopmentBlock() async {
        let store = makeStore(clock: TestClock())
        await store.send(.popoverVisibilityChanged(true)) { $0.isPopoverOpen = true }
        await store.receive(\.developer.popoverOpened)
        await store.send(.popoverVisibilityChanged(false)) { $0.isPopoverOpen = false }
        await store.skipReceivedActions(strict: false)
    }

    @Test func slowsDownAndOnlyTicksTheCPUWhileClosed() async {
        let clock = TestClock()
        let defaults = makeDefaults()
        defaults.set(true, forKey: "showsMenuBarPercent")
        let store = makeStore(clock: clock, defaults: defaults)
        let reads = LockIsolated(0)
        store.dependencies.cpu.read = {
            reads.withValue { $0 += 1 }
            return CPUSample(ticks: [], load: LoadAverage(one: 0, five: 0, fifteen: 0))
        }
        await store.send(.popoverVisibilityChanged(true)) { $0.isPopoverOpen = true }
        await store.receive(\.tick)
        await store.send(.popoverVisibilityChanged(false)) { $0.isPopoverOpen = false }
        await store.receive(\.tick)
        await store.receive(\.cpu.tick)
        await store.receive(\.cpu.sampled)
        let before = reads.value

        // The closed interval is 5 s: the next tick is not due after 4 s but after 5.
        await clock.advance(by: .seconds(4))
        #expect(reads.value == before)
        await clock.advance(by: .seconds(1))
        await store.receive(\.tick)
        await store.receive(\.cpu.tick)
        await store.receive(\.cpu.sampled)
        #expect(reads.value == before + 1)
    }

    @Test func theCPUIsOnlySampledWhileClosedIfThePercentageIsShown() async {
        let clock = TestClock()
        let store = makeStore(clock: clock)
        let reads = LockIsolated(0)
        store.dependencies.cpu.read = {
            reads.withValue { $0 += 1 }
            return CPUSample(ticks: [], load: LoadAverage(one: 0, five: 0, fifteen: 0))
        }
        // Hidden by default: nothing is read until the popover opens.
        await store.send(.appLaunched)
        await clock.advance(by: .seconds(20))
        #expect(reads.value == 0)

        await store.send(.popoverVisibilityChanged(true)) { $0.isPopoverOpen = true }
        await store.receive(\.cpu.sampled)
        #expect(reads.value == 1)
        await store.send(.popoverVisibilityChanged(false)) { $0.isPopoverOpen = false }
        await clock.advance(by: .seconds(20))
        #expect(reads.value == 1)

        // Showing the percentage reads the CPU at once; hiding it stops the sampling.
        await store.send(.settings(.showMenuBarPercentToggled(true)))
        await store.receive(\.cpu.sampled)
        #expect(reads.value == 2)
        await store.send(.settings(.showMenuBarPercentToggled(false)))
        await clock.advance(by: .seconds(20))
        #expect(reads.value == 2)
    }

    @Test func closedTicksDoNotReachTheOtherSections() async {
        let clock = TestClock()
        let defaults = makeDefaults()
        defaults.set(true, forKey: "showsMenuBarPercent")
        let state = withDependencies { $0.defaultAppStorage = defaults } operation: { AppFeature.State() }
        let store = TestStore(initialState: state) {
            AppFeature()
        } withDependencies: {
            $0.defaultAppStorage = defaults
            $0.continuousClock = clock
            $0.cpu.read = { CPUSample(ticks: [], load: LoadAverage(one: 0, five: 0, fifteen: 0)) }
            $0.cpu.topology = { [] }
        }
        // Any other section's effect would call an unimplemented client and fail the test.
        await store.send(.tick)
        await store.receive(\.cpu.tick)
        await store.receive(\.cpu.sampled) { $0.cpu.load = LoadAverage(one: 0, five: 0, fifteen: 0) }
    }

    @Test func aRepeatedVisibilityValueDoesNothing() async {
        let clock = TestClock()
        let defaults = makeDefaults()
        let state = withDependencies { $0.defaultAppStorage = defaults } operation: { AppFeature.State() }
        let store = TestStore(initialState: state) {
            AppFeature()
        } withDependencies: {
            $0.defaultAppStorage = defaults
            $0.continuousClock = clock
        }
        await store.send(.popoverVisibilityChanged(false))
    }

    @Test func thermalStreamUpdatesTheLevel() async {
        let clock = TestClock()
        let (stream, continuation) = AsyncStream.makeStream(of: ThermalLevel.self)
        let store = makeStore(
            clock: clock,
            thermal: ThermalClient(current: { .fair }, changes: { stream })
        )
        await store.send(.appLaunched)
        await store.receive(\.thermalChanged) { $0.thermal = .fair }
        continuation.yield(.serious)
        await store.receive(\.thermalChanged) { $0.thermal = .serious }
        continuation.finish()
    }

    @Test func theFirstUsageReadHappensAtLaunch() async {
        let store = makeStore(clock: TestClock())
        await store.send(.appLaunched)
        await store.receive(\.claudeUsage.tick)
        await store.receive(\.claudeUsage.fetched) {
            $0.claudeUsage.failure = .noSubscription
            $0.claudeUsage.hasLoaded = true
        }
        await store.skipReceivedActions()
        #expect(!store.state.shows(.claude))
    }

    @Test func aSectionWithoutASubscriptionStaysHiddenButStillGetsTheTick() async {
        let store = makeStore(clock: TestClock())
        await store.send(.popoverVisibilityChanged(true)) { $0.isPopoverOpen = true }
        await store.receive(\.tick)
        await store.receive(\.claudeUsage.tick)
        await store.receive(\.claudeUsage.fetched)
        #expect(store.state.settings.isVisible(.claude))
        #expect(!store.state.shows(.claude))
        // The tick still arrives, so signing in is noticed on a later read.
        store.dependencies.date.now = Date(timeIntervalSince1970: 300)
        store.dependencies.subscriptionUsage.fetch = { _ in
            .success(SubscriptionUsage(windows: [.init(percent: 1, resetsAt: nil, durationMinutes: 300)]))
        }
        await store.send(.tick)
        await store.receive(\.claudeUsage.tick)
        await store.receive(\.claudeUsage.fetched)
        #expect(store.state.shows(.claude))
        await store.send(.popoverVisibilityChanged(false)) { $0.isPopoverOpen = false }
        await store.skipReceivedActions(strict: false)
    }

    @Test func codexIsHiddenWhenNotInstalledAndShowsOnceItHasWindows() async {
        let store = makeStore(clock: TestClock())
        store.dependencies.subscriptionUsage.fetch = { agent in
            agent == .codex ? .failure(.notInstalled) : .failure(.noSubscription)
        }
        await store.send(.popoverVisibilityChanged(true)) { $0.isPopoverOpen = true }
        await store.receive(\.tick)
        await store.receive(\.codexUsage.tick)
        await store.receive(\.codexUsage.fetched)
        #expect(store.state.settings.isVisible(.codex))
        #expect(!store.state.shows(.codex))
        store.dependencies.date.now = Date(timeIntervalSince1970: 300)
        store.dependencies.subscriptionUsage.fetch = { _ in
            .success(SubscriptionUsage(windows: [.init(percent: 19, resetsAt: nil, durationMinutes: 43_200)]))
        }
        await store.send(.tick)
        await store.receive(\.codexUsage.tick)
        await store.receive(\.codexUsage.fetched)
        #expect(store.state.shows(.codex))
        await store.send(.popoverVisibilityChanged(false)) { $0.isPopoverOpen = false }
        await store.skipReceivedActions(strict: false)
    }

    @Test func codexIsNotReadWhileItsSectionIsOff() async {
        let defaults = makeDefaults()
        defaults.set([SectionID.codex.rawValue], forKey: "hiddenSections")
        let store = makeStore(clock: TestClock(), defaults: defaults)
        let fetched = LockIsolated<[Agent]>([])
        store.dependencies.subscriptionUsage.fetch = { agent in
            fetched.withValue { $0.append(agent) }
            return .failure(.noSubscription)
        }
        await store.send(.appLaunched)
        await store.skipReceivedActions()
        #expect(fetched.value == [.claude])
    }

    @Test func aSectionShowsOnlyWithItsSettingOnAndSomethingToShow() {
        let defaults = makeDefaults()
        var state = withDependencies { $0.defaultAppStorage = defaults } operation: { AppFeature.State() }
        #expect(state.shows(.cpu))
        #expect(!state.shows(.claude))
        state.claudeUsage.failure = .failed
        #expect(state.shows(.claude))
        defaults.set([SectionID.claude.rawValue], forKey: "hiddenSections")
        let hidden = withDependencies { $0.defaultAppStorage = defaults } operation: { AppFeature.State() }
        #expect(!hidden.shows(.claude))
    }

    @Test func theBatterySectionShowsOnlyWithAnInternalBattery() {
        var state = withDependencies { $0.defaultAppStorage = makeDefaults() } operation: { AppFeature.State() }
        #expect(!state.shows(.battery))
        state.battery.status = BatteryStatus(level: 0.8, state: .onBattery)
        #expect(state.shows(.battery))
    }

    @Test func aStoredBatteryThermalSettingStillHidesTheBattery() {
        let defaults = makeDefaults()
        defaults.set(["batteryThermal"], forKey: "hiddenSections")
        var state = withDependencies { $0.defaultAppStorage = defaults } operation: { AppFeature.State() }
        state.battery.status = BatteryStatus(level: 0.8, state: .onBattery)
        #expect(!state.shows(.battery))
    }

    @Test func theBatteryIsReadAtLaunchUnlessHidden() async {
        let status = BatteryStatus(level: 0.8, state: .onBattery)
        for (hiddenSections, isRead) in [([String](), true), (["batteryThermal"], false)] {
            let defaults = makeDefaults()
            defaults.set(hiddenSections, forKey: "hiddenSections")
            let store = makeStore(clock: TestClock(), defaults: defaults)
            store.dependencies.battery.read = { status }
            await store.send(.appLaunched)
            await store.skipReceivedActions()
            #expect((store.state.battery.status != nil) == isRead)
        }
    }

    @Test func aHiddenSectionGetsNoTickButTheCPUAlwaysDoes() async {
        let clock = TestClock()
        let defaults = makeDefaults()
        // Everything but the memory is hidden, the CPU included.
        let (gate, release) = AsyncStream.makeStream(of: Void.self)
        let hidden = SectionID.allCases.filter { $0.isHideable && $0 != .memory }.map(\.rawValue)
        defaults.set(hidden, forKey: "hiddenSections")
        defaults.set(true, forKey: "showsMenuBarPercent")
        let state = withDependencies { $0.defaultAppStorage = defaults } operation: { AppFeature.State() }
        let store = TestStore(initialState: state) {
            AppFeature()
        } withDependencies: {
            $0.defaultAppStorage = defaults
            $0.continuousClock = clock
            $0.date.now = Date(timeIntervalSince1970: 0)
            $0.cleanup.scannerIDs = { [] }
            $0.cleanup.loadCache = { [:] }
            $0.cpu.read = { CPUSample(ticks: [], load: LoadAverage(one: 0, five: 0, fifteen: 0)) }
            $0.cpu.topology = { [] }
            // Held back until the CPU reading is received, so the two arrive in a fixed order.
            $0.memory.read = {
                for await _ in gate { break }
                return nil
            }
        }
        // Any other section's tick would be an unreceived action and fail the test.
        await store.send(.popoverVisibilityChanged(true)) { $0.isPopoverOpen = true }
        await store.receive(\.developer.popoverOpened) { $0.developer.hasLoadedCache = true }
        await store.receive(\.developer.cacheLoaded)
        await store.receive(\.tick)
        await store.receive(\.cpu.tick)
        await store.receive(\.memory.tick)
        await store.receive(\.cpu.sampled) { $0.cpu.load = LoadAverage(one: 0, five: 0, fifteen: 0) }
        release.yield()
        await store.receive(\.memory.sampled)
        await store.send(.popoverVisibilityChanged(false)) { $0.isPopoverOpen = false }
        await store.receive(\.tick)
        await store.receive(\.cpu.tick)
        store.exhaustivity = .off
    }

    @Test func changingTheIntervalRestartsTheLoop() async {
        let clock = TestClock()
        let store = makeStore(clock: clock)
        store.exhaustivity = .off
        await store.send(.popoverVisibilityChanged(true)) { $0.isPopoverOpen = true }
        await store.receive(\.tick)
        await store.send(.settings(.sampleIntervalChanged(5)))
        await store.receive(\.tick)
        #expect(store.state.openInterval == .seconds(5))

        await clock.advance(by: .seconds(4))
        await store.skipReceivedActions()
        await clock.advance(by: .seconds(1))
        await store.receive(\.tick)
        await store.send(.popoverVisibilityChanged(false))
        await store.skipReceivedActions(strict: false)
    }
}
