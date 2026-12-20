import ComposableArchitecture
import Testing
@testable import LastreCore
@testable import LastreFeatures

@MainActor
@Suite struct CPUFeatureTests {
    nonisolated private static let load = LoadAverage(one: 1, five: 2, fifteen: 3)
    nonisolated private static let first = CPUSample(ticks: [CPUTicks(user: 0, system: 0, idle: 0, nice: 0)], load: load)
    nonisolated private static let second = CPUSample(ticks: [CPUTicks(user: 30, system: 20, idle: 50, nice: 0)], load: load)

    @Test func firstSampleOnlySetsTheBaseline() async {
        let store = TestStore(initialState: CPUFeature.State()) {
            CPUFeature()
        } withDependencies: {
            $0.cpu.read = { Self.first }
            $0.cpu.topology = { [.performance] }
        }
        await store.send(.tick)
        await store.receive(\.sampled) {
            $0.baseline = Self.first.ticks
            $0.load = Self.load
            $0.cores = [.performance]
        }
    }

    @Test func secondSampleComputesUsageAndHistory() async {
        var state = CPUFeature.State()
        state.baseline = Self.first.ticks
        state.cores = [.performance]
        let store = TestStore(initialState: state) {
            CPUFeature()
        } withDependencies: {
            $0.cpu.read = { Self.second }
            // The layout is known: it must not be read again.
            $0.cpu.topology = { Issue.record("topology read twice"); return [] }
        }
        await store.send(.tick)
        await store.receive(\.sampled) {
            $0.baseline = Self.second.ticks
            $0.load = Self.load
            $0.usage = CPUUsage(total: 0.5, user: 0.3, system: 0.2, perCore: [0.5])
            $0.history.append(50)
        }
    }

    @Test func aChangedCoreCountResetsTheBaseline() async {
        var state = CPUFeature.State()
        state.baseline = Self.first.ticks
        state.cores = [.performance]
        let two = CPUSample(ticks: Self.second.ticks + Self.second.ticks, load: Self.load)
        let store = TestStore(initialState: state) {
            CPUFeature()
        } withDependencies: {
            $0.cpu.read = { two }
        }
        await store.send(.tick)
        await store.receive(\.sampled) {
            $0.baseline = two.ticks
            $0.load = Self.load
        }
    }

    @Test func setExpanded() async {
        let store = TestStore(initialState: CPUFeature.State()) { CPUFeature() }
        await store.send(.setExpanded(true)) { $0.isExpanded = true }
    }
}
