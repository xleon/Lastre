import Testing
@testable import LastreCore

@Suite struct PowerSummaryTests {
    private static func sample(_ joules: [String: Double], seconds: Double) -> EnergySample {
        EnergySample(joules: joules, uptimeNanos: UInt64(seconds * 1e9))
    }

    @Test func convertsUnitsToJoules() {
        #expect(PowerSummary.joules(2000, unit: "mJ") == 2)
        #expect(PowerSummary.joules(3_000_000, unit: "uJ") == 3)
        #expect(PowerSummary.joules(3_000_000, unit: "µJ") == 3)
        #expect(PowerSummary.joules(4_000_000_000, unit: "nJ") == 4)
        #expect(PowerSummary.joules(5, unit: "kWh") == nil)
    }

    @Test func wattsAreDeltaOverTime() throws {
        let a = Self.sample(["GPU Energy": 10], seconds: 100)
        let b = Self.sample(["GPU Energy": 13], seconds: 102)
        let result = try #require(PowerSummary.compute(previous: a, current: b, alive: []))
        #expect(result.components == [PowerComponent(kind: .gpu, watts: 1.5)])
    }

    @Test func frozenChannelIsHidden() throws {
        let a = Self.sample(["GPU Energy": 10, "CPU Energy": 0], seconds: 0)
        let b = Self.sample(["GPU Energy": 12, "CPU Energy": 0], seconds: 1)
        let result = try #require(PowerSummary.compute(previous: a, current: b, alive: []))
        #expect(result.components.map(\.kind) == [.gpu])
        #expect(result.alive == ["GPU Energy"])
    }

    @Test func channelAtZeroThatLaterMovesStaysShown() throws {
        let a = Self.sample(["ANE0": 5], seconds: 0)
        let b = Self.sample(["ANE0": 6], seconds: 1)
        let c = Self.sample(["ANE0": 6], seconds: 2)
        let first = try #require(PowerSummary.compute(previous: a, current: b, alive: []))
        let second = try #require(PowerSummary.compute(previous: b, current: c, alive: first.alive))
        #expect(second.components == [PowerComponent(kind: .neuralEngine, watts: 0)])
    }

    @Test func clusterChannelsAreIgnoredAndMemoryChannelsSummed() throws {
        let a = Self.sample(["CPU Energy": 0, "ECPU": 0, "PCPU": 0, "DRAM0": 0, "DRAM1": 0], seconds: 0)
        let b = Self.sample(["CPU Energy": 4, "ECPU": 1, "PCPU": 3, "DRAM0": 1, "DRAM1": 1], seconds: 2)
        let result = try #require(PowerSummary.compute(previous: a, current: b, alive: []))
        #expect(
            result.components == [PowerComponent(kind: .cpu, watts: 2), PowerComponent(kind: .memory, watts: 1)])
        #expect(!result.alive.contains("ECPU"))
    }

    @Test func gapOverMaxReturnsNil() {
        let a = Self.sample(["GPU Energy": 0], seconds: 0)
        let b = Self.sample(["GPU Energy": 1], seconds: 6)
        #expect(PowerSummary.compute(previous: a, current: b, alive: []) == nil)
        #expect(PowerSummary.compute(previous: b, current: b, alive: []) == nil)
    }

    @Test func counterResetCountsAsZero() throws {
        let a = Self.sample(["GPU Energy": 10], seconds: 0)
        let b = Self.sample(["GPU Energy": 2], seconds: 1)
        let result = try #require(PowerSummary.compute(previous: a, current: b, alive: ["GPU Energy"]))
        #expect(result.components == [PowerComponent(kind: .gpu, watts: 0)])
    }
}
