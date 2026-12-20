import ComposableArchitecture
import Foundation
import LastreCore
import Testing
@testable import LastreFeatures

@MainActor
@Suite struct AppFeatureTests {
    private func makeStore(
        clock: TestClock<Duration>,
        thermal: ThermalClient = ThermalClient(current: { .nominal }, changes: { AsyncStream { $0.finish() } })
    ) -> TestStoreOf<AppFeature> {
        let store = TestStore(initialState: AppFeature.State()) {
            AppFeature()
        } withDependencies: {
            $0.continuousClock = clock
            $0.thermal = thermal
            $0.date.now = Date(timeIntervalSince1970: 0)
            $0.gpu.read = { nil }
            $0.network.sample = { NetworkSample(counters: [], uptimeNanos: 0) }
            $0.memory.read = { nil }
            $0.storage.read = { nil }
            $0.battery.read = { nil }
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
        let store = TestStore(initialState: AppFeature.State()) {
            AppFeature()
        } withDependencies: {
            $0.continuousClock = clock
        }
        // Any child effect would call an unimplemented client and fail the test.
        await store.send(.tick)
        await store.receive(\.cpu.tick)
    }

    @Test func aRepeatedVisibilityValueDoesNothing() async {
        let clock = TestClock()
        let store = TestStore(initialState: AppFeature.State()) {
            AppFeature()
        } withDependencies: {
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
}
