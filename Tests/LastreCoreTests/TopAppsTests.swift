import Darwin
import Testing
@testable import LastreCore

@Suite struct TopAppsTests {
    static let unit = Timebase(numer: 1, denom: 1)

    static func sample(_ ticks: UInt64, memory: UInt64 = 0, start: UInt64 = 1, responsible: pid_t) -> ProcessSample {
        ProcessSample(cpuTicks: ticks, footprint: memory, startTime: start, responsible: responsible)
    }

    static func snapshot(time: UInt64, _ samples: [pid_t: ProcessSample], denied: Int = 0) -> ProcessSnapshot {
        ProcessSnapshot(time: time, denied: denied, samples: samples)
    }

    static func usage(_ usages: [AppUsage], _ pid: pid_t) -> AppUsage? { usages.first { $0.id == pid } }

    @Test func cpuIsTheDeltaOverElapsedTime() {
        let previous = Self.snapshot(time: 1_000, [1: Self.sample(0, responsible: 1)])
        let current = Self.snapshot(time: 2_000, [1: Self.sample(500, responsible: 1)])
        let usages = TopApps.compute(previous: previous, current: current, timebase: Self.unit, coreCount: 1)
        #expect(Self.usage(usages, 1)?.cpu == 0.5)
    }

    @Test func cpuIsAShareOfAllTheCores() {
        let previous = Self.snapshot(time: 0, [1: Self.sample(0, responsible: 1)])
        let current = Self.snapshot(time: 1_000, [1: Self.sample(2_000, responsible: 1)])
        let usages = TopApps.compute(previous: previous, current: current, timebase: Self.unit, coreCount: 8)
        #expect(Self.usage(usages, 1)?.cpu == 0.25)
    }

    @Test func timebaseConvertsTicksToNanoseconds() {
        // Apple silicon: 125/3. 24 ticks are 1000 ns.
        let previous = Self.snapshot(time: 0, [1: Self.sample(0, responsible: 1)])
        let current = Self.snapshot(time: 2_000, [1: Self.sample(48, responsible: 1)])
        let usages = TopApps.compute(previous: previous, current: current, timebase: Timebase(numer: 125, denom: 3), coreCount: 1)
        #expect(Self.usage(usages, 1)?.cpu == 1.0)
        let unconverted = TopApps.compute(previous: previous, current: current, timebase: Self.unit, coreCount: 1)
        #expect(Self.usage(unconverted, 1)?.cpu == 0.024)
    }

    @Test func newPidHasNoCPUButCountsItsMemory() {
        let previous = Self.snapshot(time: 0, [:])
        let current = Self.snapshot(time: 1_000, [7: Self.sample(900, memory: 64, responsible: 7)])
        let usage = Self.usage(TopApps.compute(previous: previous, current: current, timebase: Self.unit, coreCount: 1), 7)
        #expect(usage?.cpu == 0)
        #expect(usage?.memory == 64)
    }

    @Test func vanishedPidIsDropped() {
        let previous = Self.snapshot(time: 0, [7: Self.sample(0, responsible: 7)])
        let current = Self.snapshot(time: 1_000, [:])
        #expect(TopApps.compute(previous: previous, current: current, timebase: Self.unit, coreCount: 1).isEmpty)
    }

    @Test func reusedPidIsNotComparedWithTheOldProcess() {
        let previous = Self.snapshot(time: 0, [7: Self.sample(10_000, start: 1, responsible: 7)])
        let current = Self.snapshot(time: 1_000, [7: Self.sample(100, start: 2, responsible: 7)])
        #expect(Self.usage(TopApps.compute(previous: previous, current: current, timebase: Self.unit, coreCount: 1), 7)?.cpu == 0)
    }

    @Test func negativeDeltaIsDiscarded() {
        let previous = Self.snapshot(time: 0, [7: Self.sample(500, responsible: 7)])
        let current = Self.snapshot(time: 1_000, [7: Self.sample(100, responsible: 7)])
        #expect(Self.usage(TopApps.compute(previous: previous, current: current, timebase: Self.unit, coreCount: 1), 7)?.cpu == 0)
    }

    @Test func noElapsedTimeMeansNoCPU() {
        let previous = Self.snapshot(time: 1_000, [7: Self.sample(0, responsible: 7)])
        let current = Self.snapshot(time: 1_000, [7: Self.sample(100, responsible: 7)])
        #expect(Self.usage(TopApps.compute(previous: previous, current: current, timebase: Self.unit, coreCount: 1), 7)?.cpu == 0)
    }

    @Test func helpersGroupUnderTheirResponsibleProcess() {
        let previous = Self.snapshot(time: 0, [
            1: Self.sample(0, responsible: 1),
            2: Self.sample(0, responsible: 1),
            3: Self.sample(0, responsible: 1),
            9: Self.sample(0, responsible: 9),
        ])
        let current = Self.snapshot(time: 1_000, [
            1: Self.sample(250, memory: 10, responsible: 1),
            2: Self.sample(250, memory: 20, responsible: 1),
            3: Self.sample(500, memory: 30, responsible: 1),
            9: Self.sample(50, memory: 5, responsible: 9),
        ])
        let usages = TopApps.compute(previous: previous, current: current, timebase: Self.unit, coreCount: 1)
        #expect(usages.count == 2)
        #expect(Self.usage(usages, 1) == AppUsage(id: 1, cpu: 1.0, memory: 60))
        #expect(Self.usage(usages, 9) == AppUsage(id: 9, cpu: 0.05, memory: 5))
    }

    @Test func missingResponsibleFallsBackToTheProcessItself() {
        let previous = Self.snapshot(time: 0, [5: Self.sample(0, responsible: 99)])
        let current = Self.snapshot(time: 1_000, [5: Self.sample(100, memory: 8, responsible: 99)])
        let usages = TopApps.compute(previous: previous, current: current, timebase: Self.unit, coreCount: 1)
        #expect(usages == [AppUsage(id: 5, cpu: 0.1, memory: 8)])
    }

    @Test func topFiveSortsByTheMetric() {
        let usages = (1...8).map { AppUsage(id: pid_t($0), cpu: Double($0), memory: UInt64(100 - $0)) }
        let byCPU = TopApps.top(usages, by: .cpu) { "\($0)" }
        #expect(byCPU.map(\.id) == [8, 7, 6, 5, 4])
        let byMemory = TopApps.top(usages, by: .memory) { "\($0)" }
        #expect(byMemory.map(\.id) == [1, 2, 3, 4, 5])
    }

    @Test func tiesBreakByNameThenPid() {
        let usages = [
            AppUsage(id: 1, cpu: 1, memory: 0),
            AppUsage(id: 2, cpu: 1, memory: 0),
            AppUsage(id: 3, cpu: 1, memory: 0),
            AppUsage(id: 4, cpu: 2, memory: 0),
        ]
        let names: [pid_t: String] = [1: "Zed", 2: "Alpha", 3: "Alpha", 4: "Mid"]
        let top = TopApps.top(usages, by: .cpu, count: 4) { names[$0] ?? "" }
        #expect(top.map(\.id) == [4, 2, 3, 1])
    }

    @Test func readerSeesThisProcess() {
        let snapshot = ProcessReader().snapshot()
        let me = snapshot.samples[getpid()]
        #expect(me != nil)
        #expect((me?.footprint ?? 0) > 0)
        #expect(snapshot.samples.count > 10)
    }
}
