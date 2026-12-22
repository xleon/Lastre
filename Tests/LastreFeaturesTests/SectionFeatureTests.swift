import ComposableArchitecture
import Foundation
import Testing
@testable import LastreCore
@testable import LastreFeatures

@MainActor
@Suite struct SectionFeatureTests {
    // MARK: GPU

    @Test func gpuFirstNilMarksItUnavailable() async {
        let store = TestStore(initialState: GPUFeature.State()) {
            GPUFeature()
        } withDependencies: {
            $0.gpu.read = { nil }
        }
        await store.send(.tick)
        await store.receive(\.sampled) {
            $0.hasSampled = true
            $0.isAvailable = false
        }
    }

    @Test func gpuLaterNilKeepsTheLastValue() async {
        var state = GPUFeature.State()
        state.hasSampled = true
        state.utilization = 0.4
        let store = TestStore(initialState: state) {
            GPUFeature()
        } withDependencies: {
            $0.gpu.read = { nil }
        }
        await store.send(.tick)
        await store.receive(\.sampled)
    }

    @Test func gpuRecordsUtilizationAsPercent() async {
        let store = TestStore(initialState: GPUFeature.State()) {
            GPUFeature()
        } withDependencies: {
            $0.gpu.read = { 0.25 }
        }
        await store.send(.tick)
        await store.receive(\.sampled) {
            $0.hasSampled = true
            $0.utilization = 0.25
            $0.history.append(25)
        }
    }

    // MARK: Network

    @Test func networkFirstSampleOnlySetsTheBaseline() async {
        let first = NetworkSample(counters: [InterfaceCounters(name: "en0", rx: 100, tx: 50)], uptimeNanos: 1_000_000_000)
        let store = TestStore(initialState: NetworkFeature.State()) {
            NetworkFeature()
        } withDependencies: {
            $0.network.sample = { first }
        }
        await store.send(.tick)
        await store.receive(\.sampled) { $0.baseline = first }
    }

    @Test func networkSecondSampleComputesTheRate() async {
        let first = NetworkSample(counters: [InterfaceCounters(name: "en0", rx: 1000, tx: 500)], uptimeNanos: 10_000_000_000)
        let second = NetworkSample(counters: [InterfaceCounters(name: "en0", rx: 3000, tx: 1500)], uptimeNanos: 12_000_000_000)
        var state = NetworkFeature.State()
        state.baseline = first
        let store = TestStore(initialState: state) {
            NetworkFeature()
        } withDependencies: {
            $0.network.sample = { second }
        }
        await store.send(.tick)
        await store.receive(\.sampled) {
            $0.baseline = second
            $0.down = 1000
            $0.up = 500
            $0.downHistory.append(1000)
            $0.upHistory.append(500)
        }
    }

    @Test func networkLongGapClearsTheRateAndRebases() async {
        let first = NetworkSample(counters: [InterfaceCounters(name: "en0", rx: 1000, tx: 500)], uptimeNanos: 0)
        let second = NetworkSample(counters: [InterfaceCounters(name: "en0", rx: 9000, tx: 900)], uptimeNanos: 60_000_000_000)
        var state = NetworkFeature.State()
        state.baseline = first
        state.down = 10
        state.up = 5
        let store = TestStore(initialState: state) {
            NetworkFeature()
        } withDependencies: {
            $0.network.sample = { second }
        }
        await store.send(.tick)
        await store.receive(\.sampled) {
            $0.baseline = second
            $0.down = nil
            $0.up = nil
        }
    }

    /// The interface counts nothing received: the download comes from the processes.
    @Test func networkReadsTheProcessesWhenReceivedBytesAreNotCounted() async {
        func sample(tx: UInt64, at seconds: UInt64) -> NetworkSample {
            NetworkSample(counters: [InterfaceCounters(name: "en0", rx: 0, tx: tx)], uptimeNanos: seconds * 1_000_000_000)
        }
        let samples = [sample(tx: 5_000_000, at: 10), sample(tx: 5_002_000, at: 12), sample(tx: 5_004_000, at: 14)]
        let reads = [
            ProcessTraffic(received: ["a.1": 1000], uptimeNanos: 12_000_000_000),
            ProcessTraffic(received: ["a.1": 7000], uptimeNanos: 14_000_000_000),
        ]
        let sampleIndex = LockIsolated(0)
        let readIndex = LockIsolated(0)
        let store = TestStore(initialState: NetworkFeature.State()) {
            NetworkFeature()
        } withDependencies: {
            $0.network.sample = { sampleIndex.withValue { index in defer { index += 1 }; return samples[index] } }
            $0.network.processTraffic = { readIndex.withValue { index in defer { index += 1 }; return reads[index] } }
        }
        await store.send(.tick)
        await store.receive(\.sampled) { $0.baseline = samples[0] }

        await store.send(.tick)
        await store.receive(\.sampled) {
            $0.baseline = samples[1]
            $0.up = 1000
            $0.upHistory.append(1000)
            $0.isReadingProcesses = true
        }
        await store.receive(\.processesRead) {
            $0.isReadingProcesses = false
            $0.processBaseline = reads[0]
        }

        await store.send(.tick)
        await store.receive(\.sampled) {
            $0.baseline = samples[2]
            $0.upHistory.append(1000)
            $0.isReadingProcesses = true
        }
        await store.receive(\.processesRead) {
            $0.isReadingProcesses = false
            $0.processBaseline = reads[1]
            $0.down = 3000
            $0.downHistory.append(3000)
        }
    }

    @Test func networkDoesNotStartASecondProcessRead() async {
        let first = NetworkSample(counters: [InterfaceCounters(name: "en0", rx: 0, tx: 5_000_000)], uptimeNanos: 10_000_000_000)
        let second = NetworkSample(counters: [InterfaceCounters(name: "en0", rx: 0, tx: 5_002_000)], uptimeNanos: 12_000_000_000)
        var state = NetworkFeature.State()
        state.baseline = first
        state.isReadingProcesses = true
        let store = TestStore(initialState: state) { NetworkFeature() }
        await store.send(.sampled(second)) {
            $0.baseline = second
            $0.up = 1000
            $0.upHistory.append(1000)
        }
    }

    // MARK: Disk activity

    @Test func diskNeedsTwoSamplesForARate() async {
        let samples = [
            DiskSample(disks: [1: .init(read: 1000, written: 500)], uptimeNanos: 10_000_000_000),
            DiskSample(disks: [1: .init(read: 5000, written: 1500)], uptimeNanos: 12_000_000_000),
        ]
        let store = TestStore(initialState: DiskFeature.State()) { DiskFeature() }
        await store.send(.sampled(samples[0])) { $0.baseline = samples[0] }
        await store.send(.sampled(samples[1])) {
            $0.baseline = samples[1]
            $0.rate = DiskRate(read: 2000, written: 500)
            $0.readHistory.append(2000)
            $0.writeHistory.append(500)
        }
    }

    @Test func diskWithoutPhysicalDisksShowsNothing() async {
        let empty = DiskSample(disks: [:], uptimeNanos: 12_000_000_000)
        var state = DiskFeature.State()
        state.baseline = DiskSample(disks: [:], uptimeNanos: 10_000_000_000)
        let store = TestStore(initialState: state) { DiskFeature() }
        await store.send(.sampled(empty)) { $0.baseline = empty }
    }

    // MARK: Storage

    @Test func storageReadsAtMostEveryThirtySeconds() async {
        let usage = StorageUsage.compute(total: 1000, available: 400)
        let now = LockIsolated(Date(timeIntervalSince1970: 1_000))
        let store = TestStore(initialState: StorageFeature.State()) {
            StorageFeature()
        } withDependencies: {
            $0.date.now = now.value
            $0.storage.read = { usage }
        }
        await store.send(.tick) { $0.lastRead = Date(timeIntervalSince1970: 1_000) }
        await store.receive(\.sampled) { $0.usage = usage }

        store.dependencies.date.now = Date(timeIntervalSince1970: 1_020)
        await store.send(.tick)

        store.dependencies.date.now = Date(timeIntervalSince1970: 1_031)
        await store.send(.tick) { $0.lastRead = Date(timeIntervalSince1970: 1_031) }
        await store.receive(\.sampled)
    }

    // MARK: Memory

    @Test func memoryExpansionLivesInState() async {
        let store = TestStore(initialState: MemoryFeature.State()) { MemoryFeature() }
        await store.send(.setExpanded(true)) { $0.isExpanded = true }
        await store.send(.setExpanded(false)) { $0.isExpanded = false }
    }

    @Test func memorySampledStoresStatsPressureAndHistory() async {
        let stats = MemoryStats(app: 4 << 30, wired: 2 << 30, compressed: 1 << 30, cached: 1 << 30, swapUsed: 0, total: 16 << 30)
        let snapshot = MemorySnapshot(stats: stats, pressure: .warning)
        let store = TestStore(initialState: MemoryFeature.State()) {
            MemoryFeature()
        } withDependencies: {
            $0.memory.read = { snapshot }
        }
        await store.send(.tick)
        await store.receive(\.sampled) {
            $0.stats = stats
            $0.pressure = .warning
            $0.history.append(stats.usedPercent)
        }
    }

    // MARK: Battery

    @Test func batterySampledStoresTheStatusAndReadsTheHealth() async {
        let status = BatteryStatus(level: 0.8, state: .onBattery)
        let health = BatteryHealth(cycleCount: 194, designCycleCount: 1000, maximumCapacity: 79, condition: .serviceRecommended)
        let now = Date(timeIntervalSince1970: 1000)
        let store = TestStore(initialState: BatteryFeature.State()) {
            BatteryFeature()
        } withDependencies: {
            $0.battery.read = { status }
            $0.battery.health = { health }
            $0.date.now = now
        }
        await store.send(.tick)
        await store.receive(\.sampled) {
            $0.status = status
            $0.healthReadAt = now
        }
        await store.receive(\.healthRead) { $0.health = health }
    }

    @Test func batteryHealthIsReadAgainOnlyAfterAnHour() async {
        let status = BatteryStatus(level: 0.8, state: .onBattery)
        let health = BatteryHealth(cycleCount: 1)
        let start = Date(timeIntervalSince1970: 1000)
        let counter = LockIsolated(0)
        let clock = LockIsolated(start)
        let store = TestStore(initialState: BatteryFeature.State()) {
            BatteryFeature()
        } withDependencies: {
            $0.battery.read = { status }
            $0.battery.health = {
                counter.withValue { $0 += 1 }
                return health
            }
            $0.date = DateGenerator { clock.value }
        }
        await store.send(.tick)
        await store.receive(\.sampled) {
            $0.status = status
            $0.healthReadAt = start
        }
        await store.receive(\.healthRead) { $0.health = health }

        clock.setValue(start.addingTimeInterval(3599))
        await store.send(.tick)
        await store.receive(\.sampled)
        #expect(counter.value == 1)

        let later = start.addingTimeInterval(3600)
        clock.setValue(later)
        await store.send(.tick)
        await store.receive(\.sampled) { $0.healthReadAt = later }
        await store.receive(\.healthRead)
        #expect(counter.value == 2)
    }

    @Test func batteryWithoutAStatusDoesNotReadTheHealth() async {
        let store = TestStore(initialState: BatteryFeature.State()) {
            BatteryFeature()
        } withDependencies: {
            $0.battery.read = { nil }
            $0.date.now = Date(timeIntervalSince1970: 1000)
        }
        await store.send(.tick)
        await store.receive(\.sampled)
    }

    @Test func aFailedHealthReadKeepsThePreviousHealth() async {
        let health = BatteryHealth(cycleCount: 194)
        var state = BatteryFeature.State()
        state.health = health
        let store = TestStore(initialState: state) { BatteryFeature() }
        await store.send(.healthRead(nil))
        #expect(store.state.health == health)
    }

    @Test func batteryExpandsAndCollapses() async {
        let store = TestStore(initialState: BatteryFeature.State()) { BatteryFeature() }
        await store.send(.setExpanded(true)) { $0.isExpanded = true }
        await store.send(.setExpanded(false)) { $0.isExpanded = false }
    }
}
