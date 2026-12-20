import Testing

@testable import LastreCore

@Suite struct MemoryStatsTests {
    private let counts = VMCounts(internalPages: 300, purgeable: 50, wired: 100, compressor: 200, external: 80)

    @Test func computesFiguresWith16KPages() {
        let stats = MemoryStats.make(counts: counts, pageSize: 16_384, physical: 1_000_000, swapUsed: 42)
        #expect(stats.app == 250 * 16_384)
        #expect(stats.wired == 100 * 16_384)
        #expect(stats.compressed == 200 * 16_384)
        #expect(stats.used == 550 * 16_384)
        #expect(stats.cached == 130 * 16_384)
        #expect(stats.swapUsed == 42)
        #expect(stats.total == 1_000_000)
    }

    @Test func computesFiguresWith4KPages() {
        let stats = MemoryStats.make(counts: counts, pageSize: 4_096, physical: 1_000_000, swapUsed: 0)
        #expect(stats.app == 250 * 4_096)
        #expect(stats.used == 550 * 4_096)
        #expect(stats.cached == 130 * 4_096)
    }

    @Test func purgeableAboveInternalSaturatesAtZero() {
        let odd = VMCounts(internalPages: 10, purgeable: 25, wired: 5, compressor: 5, external: 0)
        let stats = MemoryStats.make(counts: odd, pageSize: 4_096, physical: 1_000_000, swapUsed: 0)
        #expect(stats.app == 0)
        #expect(stats.used == 10 * 4_096)
        #expect(stats.cached == 25 * 4_096)
    }

    @Test func usedPercentIsClampedAndHandlesZeroTotal() {
        let stats = MemoryStats.make(counts: counts, pageSize: 1, physical: 1_100, swapUsed: 0)
        #expect(stats.usedPercent == 50)
        let over = MemoryStats.make(counts: counts, pageSize: 1, physical: 100, swapUsed: 0)
        #expect(over.usedPercent == 100)
        let none = MemoryStats.make(counts: counts, pageSize: 1, physical: 0, swapUsed: 0)
        #expect(none.usedPercent == 0)
    }

    @Test func mapsPressureLevels() {
        #expect(MemoryPressure(sysctlValue: 1) == .normal)
        #expect(MemoryPressure(sysctlValue: 2) == .warning)
        #expect(MemoryPressure(sysctlValue: 4) == .critical)
        #expect(MemoryPressure(sysctlValue: 0) == nil)
        #expect(MemoryPressure(sysctlValue: 3) == nil)
        #expect(MemoryPressure(sysctlValue: 8) == nil)
    }

    @Test func readerReturnsPlausibleValues() throws {
        let snapshot = try #require(MemoryReader().read())
        #expect(snapshot.stats.total > 0)
        #expect(snapshot.stats.used > 0)
        #expect(snapshot.stats.used < snapshot.stats.total)
    }
}
