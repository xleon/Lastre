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
        }
        await store.send(.setExpanded(true)) { $0.isExpanded = true }
        await store.receive(\.tick)
        await store.receive(\.sampled) {
            $0.hasSampled = true
            $0.chip = TemperatureStat(average: 50, maximum: 60, count: 2, performanceAverage: 60)
            $0.gpu = TemperatureStat(average: 50, maximum: 50, count: 1)
            $0.fans = [Fan(index: 0, current: 1200, minimum: 1000, maximum: 5000)]
        }
    }

    @Test func emptyFirstSampleHidesTheSection() async {
        let store = TestStore(initialState: PowerFeature.State()) {
            PowerFeature()
        } withDependencies: {
            $0.sensors.temperatures = { [] }
            $0.sensors.fans = { [] }
        }
        await store.send(.setExpanded(true)) { $0.isExpanded = true }
        await store.receive(\.tick)
        await store.receive(\.sampled) {
            $0.hasSampled = true
            $0.hasData = false
        }
        // Hidden for good: later ticks don't read.
        await store.send(.tick)
    }

    @Test func laterEmptySampleKeepsTheSectionVisible() async {
        var state = PowerFeature.State()
        state.isExpanded = true
        state.hasSampled = true
        state.chip = TemperatureStat(average: 50, maximum: 60, count: 2)
        let store = TestStore(initialState: state) {
            PowerFeature()
        } withDependencies: {
            $0.sensors.temperatures = { [] }
            $0.sensors.fans = { [] }
        }
        await store.send(.tick)
        await store.receive(\.sampled) {
            $0.chip = nil
        }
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
}
