import ComposableArchitecture
import Foundation
import Testing
@testable import LastreCore
@testable import LastreFeatures

@MainActor
@Suite struct TopAppsFeatureTests {
    nonisolated static func snapshot(time: UInt64, ticks: UInt64, denied: Int = 0) -> ProcessSnapshot {
        ProcessSnapshot(time: time, denied: denied, samples: [
            1: ProcessSample(cpuTicks: ticks, footprint: 100, startTime: 1, responsible: 1),
            2: ProcessSample(cpuTicks: 0, footprint: 300, startTime: 1, responsible: 2),
        ])
    }

    @Test func collapsedDoesNotReadAnything() async {
        // `snapshot` is not overridden: reading it would fail the test.
        let store = TestStore(initialState: TopAppsFeature.State()) {
            TopAppsFeature()
        }
        await store.send(.tick)
    }

    @Test func firstTickIsTheBaselineAndTheSecondPublishes() async {
        let snapshots = LockIsolated([Self.snapshot(time: 1_000, ticks: 0), Self.snapshot(time: 2_000, ticks: 500, denied: 3)])
        var state = TopAppsFeature.State()
        state.isExpanded = true
        let store = TestStore(initialState: state) {
            TopAppsFeature()
        } withDependencies: {
            $0.processes.snapshot = { snapshots.withValue { $0.removeFirst() } }
            $0.processes.timebase = { Timebase(numer: 1, denom: 1) }
            $0.processes.coreCount = { 2 }
            $0.processes.identity = { AppIdentity(name: "App \($0)", bundlePath: nil) }
        }

        await store.send(.tick)
        await store.receive(\.sampled) {
            $0.previous = Self.snapshot(time: 1_000, ticks: 0)
        }

        await store.send(.tick)
        await store.receive(\.sampled) {
            $0.previous = Self.snapshot(time: 2_000, ticks: 500, denied: 3)
            $0.denied = 3
            $0.cpuTop = [
                .init(id: 1, name: "App 1", bundlePath: nil, cpu: 0.25, memory: 100),
                .init(id: 2, name: "App 2", bundlePath: nil, cpu: 0, memory: 300),
            ]
            $0.memoryTop = [
                .init(id: 2, name: "App 2", bundlePath: nil, cpu: 0, memory: 300),
                .init(id: 1, name: "App 1", bundlePath: nil, cpu: 0.25, memory: 100),
            ]
        }
    }

    @Test func collapsingClearsTheBaselineAndTheRows() async {
        var state = TopAppsFeature.State()
        state.isExpanded = true
        state.previous = Self.snapshot(time: 1_000, ticks: 0)
        state.denied = 2
        state.cpuTop = [.init(id: 1, name: "A", bundlePath: nil, cpu: 1, memory: 1)]
        let store = TestStore(initialState: state) {
            TopAppsFeature()
        }
        await store.send(.setExpanded(false)) {
            $0.isExpanded = false
            $0.previous = nil
            $0.denied = 0
            $0.cpuTop = []
        }
    }

    @Test func aSampleArrivingAfterCollapsingIsIgnored() async {
        let store = TestStore(initialState: TopAppsFeature.State()) {
            TopAppsFeature()
        }
        await store.send(.sampled(Self.snapshot(time: 1_000, ticks: 0)))
    }

    @Test func expandingAgainStartsFromANewBaseline() async {
        let store = TestStore(initialState: TopAppsFeature.State()) {
            TopAppsFeature()
        } withDependencies: {
            $0.processes.snapshot = { Self.snapshot(time: 9_000, ticks: 0) }
        }
        await store.send(.setExpanded(true)) { $0.isExpanded = true }
        await store.send(.tick)
        await store.receive(\.sampled) { $0.previous = Self.snapshot(time: 9_000, ticks: 0) }
        #expect(store.state.cpuTop.isEmpty)
    }

    @Test func metricSwitchesTheRows() async {
        let store = TestStore(initialState: TopAppsFeature.State()) {
            TopAppsFeature()
        }
        await store.send(.setMetric(.memory)) { $0.metric = .memory }
    }
}
