import Testing
@testable import LastreCore

@Suite struct NetworkRateTests {
    private func iface(_ name: String, _ rx: UInt64, _ tx: UInt64) -> InterfaceCounters {
        InterfaceCounters(name: name, rx: rx, tx: tx)
    }

    @Test func sumsInterfacesAndDividesByElapsed() throws {
        let rate = try #require(NetworkRate.compute(
            previous: [iface("en0", 1000, 500), iface("en1", 0, 0)],
            current: [iface("en0", 3000, 900), iface("en1", 1000, 100)],
            elapsed: 2
        ))
        #expect(rate.down == 1500)
        #expect(rate.up == 250)
    }

    @Test func ignoresInterfaceThatAppeared() throws {
        let rate = try #require(NetworkRate.compute(
            previous: [iface("en0", 100, 100)],
            current: [iface("en0", 200, 100), iface("en1", 9_000_000, 9_000_000)],
            elapsed: 1
        ))
        #expect(rate.down == 100)
        #expect(rate.up == 0)
    }

    @Test func ignoresInterfaceThatDisappeared() throws {
        let rate = try #require(NetworkRate.compute(
            previous: [iface("en0", 100, 100), iface("en1", 500, 500)],
            current: [iface("en0", 300, 200)],
            elapsed: 1
        ))
        #expect(rate.down == 200)
        #expect(rate.up == 100)
    }

    @Test func counterGoingDownContributesZero() throws {
        let rate = try #require(NetworkRate.compute(
            previous: [iface("en0", 5000, 5000), iface("en1", 100, 100)],
            current: [iface("en0", 10, 6000), iface("en1", 200, 100)],
            elapsed: 1
        ))
        #expect(rate.down == 100)
        #expect(rate.up == 1000)
    }

    @Test func receivedCounterStuckAtZeroHasNoDownload() throws {
        let rate = try #require(NetworkRate.compute(
            previous: [iface("en0", 0, 5_000_000)], current: [iface("en0", 0, 5_002_000)], elapsed: 2))
        #expect(rate.down == nil)
        #expect(rate.up == 1000)
    }

    /// A counter seen frozen at the bytes of the interface's first moments (aristocratos/btop#1850).
    @Test func receivedCounterFrozenAboveZeroHasNoDownload() throws {
        let rate = try #require(NetworkRate.compute(
            previous: [iface("en0", 271_360, 224_531_456)], current: [iface("en0", 271_360, 224_796_672)], elapsed: 2))
        #expect(rate.down == nil)
    }

    /// What Ethernet received doesn't hide that Wi-Fi isn't counted.
    @Test func oneStuckInterfaceIsEnough() {
        #expect(!NetworkRate.countsReceived([iface("en0", 0, 5_000_000), iface("en7", 900_000_000, 5_000_000)]))
        #expect(NetworkRate.countsReceived([iface("en0", 0, 0), iface("en7", 900_000_000, 5_000_000)]))
    }

    @Test func zeroReceivedWithLittleSentIsZero() throws {
        let rate = try #require(NetworkRate.compute(
            previous: [iface("en0", 0, 0)], current: [iface("en0", 0, 2000)], elapsed: 2))
        #expect(rate.down == 0)
    }

    @Test func idleInterfaceThatHasReceivedIsZero() throws {
        let rate = try #require(NetworkRate.compute(
            previous: [iface("en0", 3_000_000, 5_000_000)], current: [iface("en0", 3_000_000, 5_000_000)], elapsed: 2))
        #expect(rate.down == 0)
    }

    @Test func largeElapsedMakesNewBaseline() {
        let previous = [iface("en0", 0, 0)]
        let current = [iface("en0", 1000, 1000)]
        #expect(NetworkRate.compute(previous: previous, current: current, elapsed: 5.1) == nil)
        #expect(NetworkRate.compute(previous: previous, current: current, elapsed: 5) != nil)
    }

    @Test func nonPositiveElapsedIsRejected() {
        let counters = [iface("en0", 0, 0)]
        #expect(NetworkRate.compute(previous: counters, current: counters, elapsed: 0) == nil)
        #expect(NetworkRate.compute(previous: counters, current: counters, elapsed: -1) == nil)
    }

    @Test func noInterfacesIsZero() throws {
        let rate = try #require(NetworkRate.compute(previous: [], current: [], elapsed: 1))
        #expect(rate.down == 0)
        #expect(rate.up == 0)
    }

    @Test func readerReturnsOnlyCountedInterfaces() {
        for counters in NetworkReader().read() {
            #expect(counters.name.hasPrefix("en"))
        }
    }
}
