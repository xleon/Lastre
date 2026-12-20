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
            $0.battery.read = { nil }
            $0.cleanup.scannerIDs = { [] }
            $0.cleanup.loadCache = { [:] }
            $0.claudeUsage.fetch = { .failure(.unavailable) }
        }
        store.exhaustivity = .off
        return store
    }

    @Test func ticksImmediatelyAndEverySecondWhileOpen() async {
        let clock = TestClock()
        let store = makeStore(clock: clock)
        await store.send(.appLaunched)
        await store.send(.popoverVisibilityChanged(true)) { $0.isPopoverOpen = true }
        await store.receive(\.tick)
        await store.receive(\.gpu.tick)
        await clock.advance(by: .seconds(1))
        await store.receive(\.tick)
        await store.receive(\.memory.tick)
        await clock.advance(by: .seconds(1))
        await store.receive(\.tick)
        await store.send(.popoverVisibilityChanged(false)) { $0.isPopoverOpen = false }
        await store.skipReceivedActions()
    }

    @Test func openingThePopoverRefreshesTheDevelopmentBlock() async {
        let store = makeStore(clock: TestClock())
        await store.send(.popoverVisibilityChanged(true)) { $0.isPopoverOpen = true }
        await store.receive(\.developer.popoverOpened)
        await store.send(.popoverVisibilityChanged(false)) { $0.isPopoverOpen = false }
        await store.skipReceivedActions()
    }

    @Test func slowsDownAndOnlyTicksTheCPUWhileClosed() async {
        let clock = TestClock()
        let store = makeStore(clock: clock)
        await store.send(.popoverVisibilityChanged(true)) { $0.isPopoverOpen = true }
        await store.receive(\.tick)
        await store.send(.popoverVisibilityChanged(false)) { $0.isPopoverOpen = false }
        await store.receive(\.tick)
        await store.receive(\.cpu.tick)

        // The closed interval is 2 s: the next tick is not due after 1 s but after 2.
        await clock.advance(by: .seconds(2))
        await store.receive(\.tick)
        await store.receive(\.cpu.tick)
    }

    @Test func closedTicksDoNotReachTheOtherSections() async {
        let clock = TestClock()
        let defaults = makeDefaults()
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

    @Test func aHiddenSectionGetsNoTickButTheCPUAlwaysDoes() async {
        let clock = TestClock()
        let defaults = makeDefaults()
        // Everything but the memory is hidden, the CPU included.
        let (gate, release) = AsyncStream.makeStream(of: Void.self)
        let hidden = SectionID.allCases.filter { $0.isHideable && $0 != .memory }.map(\.rawValue)
        defaults.set(hidden, forKey: "hiddenSections")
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
        await store.skipReceivedActions()
    }
}
