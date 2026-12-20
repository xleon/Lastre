import ComposableArchitecture
import Foundation
import Testing
@testable import LastreCore
@testable import LastreFeatures

@MainActor
@Suite struct PowerFeatureTests {
    private nonisolated static let sensors = [
        TemperatureSensor(name: "pACC MTR Temp Sensor0", celsius: 60),
        TemperatureSensor(name: "eACC MTR Temp Sensor0", celsius: 40),
        TemperatureSensor(name: "GPU MTR Temp Sensor0", celsius: 50),
    ]

    @Test func collapsedTickDoesNotReadSensors() async {
        let store = TestStore(initialState: PowerFeature.State()) {
            PowerFeature()
        }  // no overrides: a read would fail the test as unimplemented
        await store.send(.tick)
    }

    @Test func expandingReadsRightAway() async {
        let store = TestStore(initialState: PowerFeature.State()) {
            PowerFeature()
        } withDependencies: {
            $0.sensors.temperatures = { Self.sensors }
            $0.sensors.fans = { [Fan(index: 0, current: 1200, minimum: 1000, maximum: 5000)] }
            $0.sensors.systemPower = { 8.5 }
            $0.energy.sample = { nil }
        }
        await store.send(.setExpanded(true)) { $0.isExpanded = true }
        await store.receive(\.tick)
        await store.receive(\.sampled) {
            $0.hasSampled = true
            $0.chip = TemperatureStat(average: 50, maximum: 60, count: 2, performanceAverage: 60)
            $0.gpu = TemperatureStat(average: 50, maximum: 50, count: 1)
            $0.fans = [Fan(index: 0, current: 1200, minimum: 1000, maximum: 5000)]
        }
        await store.receive(\.powerSampled) {
            $0.hasSampledPower = true
            $0.hasEvaluated = true
            $0.system = 8.5
        }
    }

    @Test func emptyFirstSampleHidesTheSection() async {
        let store = TestStore(initialState: PowerFeature.State()) {
            PowerFeature()
        } withDependencies: {
            $0.sensors.temperatures = { [] }
            $0.sensors.fans = { [] }
            $0.sensors.systemPower = { nil }
            $0.energy.sample = { nil }
        }
        await store.send(.setExpanded(true)) { $0.isExpanded = true }
        await store.receive(\.tick)
        await store.receive(\.sampled) {
            $0.hasSampled = true
        }
        await store.receive(\.powerSampled) {
            $0.hasSampledPower = true
            $0.hasEvaluated = true
            $0.hasData = false
        }
        // Hidden for good: later ticks don't read.
        await store.send(.tick)
    }

    @Test func laterEmptySampleKeepsTheSectionVisible() async {
        var state = PowerFeature.State()
        state.isExpanded = true
        state.hasSampled = true
        state.hasSampledPower = true
        state.hasEvaluated = true
        state.chip = TemperatureStat(average: 50, maximum: 60, count: 2)
        let store = TestStore(initialState: state) {
            PowerFeature()
        } withDependencies: {
            $0.sensors.temperatures = { [] }
            $0.sensors.fans = { [] }
            $0.sensors.systemPower = { nil }
            $0.energy.sample = { nil }
        }
        await store.send(.tick)
        await store.receive(\.sampled) {
            $0.chip = nil
        }
        await store.receive(\.powerSampled)
        #expect(store.state.hasData)
    }

    @Test func collapsingStopsReading() async {
        var state = PowerFeature.State()
        state.isExpanded = true
        let store = TestStore(initialState: state) {
            PowerFeature()
        }
        await store.send(.setExpanded(false)) { $0.isExpanded = false }
        await store.send(.tick)
    }

    private nonisolated static func energy(_ gpu: Double, seconds: Double) -> EnergySample {
        EnergySample(joules: ["GPU Energy": gpu, "CPU Energy": 0], uptimeNanos: UInt64(seconds * 1e9))
    }

    @Test func firstEnergySampleOnlySetsTheBaselineAndTheSecondGivesWatts() async {
        var state = PowerFeature.State()
        state.isExpanded = true
        state.hasSampled = true
        state.hasSampledPower = true
        state.hasEvaluated = true
        let samples = LockIsolated([Self.energy(10, seconds: 0), Self.energy(12, seconds: 2)])
        let store = TestStore(initialState: state) {
            PowerFeature()
        } withDependencies: {
            $0.sensors.temperatures = { [] }
            $0.sensors.fans = { [] }
            $0.sensors.systemPower = { 7 }
            $0.energy.sample = { samples.withValue { $0.removeFirst() } }
        }
        await store.send(.tick)
        await store.receive(\.sampled)
        await store.receive(\.powerSampled) {
            $0.system = 7
            $0.energyBaseline = Self.energy(10, seconds: 0)
        }
        await store.send(.tick)
        await store.receive(\.sampled)
        await store.receive(\.powerSampled) {
            $0.energyBaseline = Self.energy(12, seconds: 2)
            $0.liveChannels = ["GPU Energy"]
            $0.components = [PowerComponent(kind: .gpu, watts: 1)]
        }
    }

    @Test func collapsingClearsTheBaselineButKeepsLiveChannels() async {
        var state = PowerFeature.State()
        state.isExpanded = true
        state.energyBaseline = Self.energy(10, seconds: 0)
        state.liveChannels = ["GPU Energy"]
        state.components = [PowerComponent(kind: .gpu, watts: 1)]
        let store = TestStore(initialState: state) {
            PowerFeature()
        }
        await store.send(.setExpanded(false)) {
            $0.isExpanded = false
            $0.energyBaseline = nil
            $0.components = []
        }
    }

    @Test func systemPowerAloneKeepsTheSectionVisible() async {
        let store = TestStore(initialState: PowerFeature.State()) {
            PowerFeature()
        } withDependencies: {
            $0.sensors.temperatures = { [] }
            $0.sensors.fans = { [] }
            $0.sensors.systemPower = { 12 }
            $0.energy.sample = { nil }
        }
        await store.send(.setExpanded(true)) { $0.isExpanded = true }
        await store.receive(\.tick)
        await store.receive(\.sampled) { $0.hasSampled = true }
        await store.receive(\.powerSampled) {
            $0.hasSampledPower = true
            $0.hasEvaluated = true
            $0.system = 12
        }
        #expect(store.state.hasData)
    }
}
