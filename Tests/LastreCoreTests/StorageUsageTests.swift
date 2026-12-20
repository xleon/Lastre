import Testing
@testable import LastreCore

@Suite struct StorageUsageTests {
    @Test func usesDesignFigures() throws {
        let usage = try #require(StorageUsage.compute(total: 1_995_000_000_000, available: 608_000_000_000))
        #expect(usage.used == 1_387_000_000_000)
        #expect(abs(usage.fraction - 1387.0 / 1995.0) < 1e-9)
    }

    @Test func clampsAvailableAboveTotal() throws {
        let usage = try #require(StorageUsage.compute(total: 100, available: 150))
        #expect(usage.used == 0)
        #expect(usage.available == 100)
        #expect(usage.fraction == 0)
    }

    @Test func clampsNegativeAvailable() throws {
        let usage = try #require(StorageUsage.compute(total: 100, available: -5))
        #expect(usage.used == 100)
    }

    @Test func zeroTotalIsNil() {
        #expect(StorageUsage.compute(total: 0, available: 0) == nil)
        #expect(StorageUsage.compute(total: -1, available: 0) == nil)
    }

    @Test func readerReadsTheStartupVolume() throws {
        let usage = try #require(StorageReader().read())
        #expect(usage.total > 0)
        #expect(usage.used <= usage.total)
    }

    @MainActor @Test func modelThrottlesReads() async {
        let model = StorageModel(minimumInterval: 3600)
        await model.sample()
        let first = model.usage
        #expect(first != nil)
        await model.sample()
        #expect(model.usage == first)
    }
}
