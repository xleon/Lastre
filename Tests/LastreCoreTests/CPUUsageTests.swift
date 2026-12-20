import Testing
@testable import LastreCore

@Suite struct CPUUsageTests {
    private func ticks(_ user: UInt32, _ system: UInt32, _ idle: UInt32, _ nice: UInt32 = 0) -> CPUTicks {
        CPUTicks(user: user, system: system, idle: idle, nice: nice)
    }

    @Test func normalDelta() throws {
        let usage = try #require(CPUUsage.compute(
            previous: [ticks(100, 50, 850), ticks(0, 0, 0)],
            current: [ticks(130, 60, 910), ticks(10, 10, 80)]
        ))
        // Core 0: 30 user + 10 system over 100; core 1: 10 + 10 over 100.
        #expect(usage.perCore[0] == 0.4)
        #expect(usage.perCore[1] == 0.2)
        #expect(abs(usage.total - 0.3) < 1e-9)
        #expect(abs(usage.user - 0.2) < 1e-9)
        #expect(abs(usage.system - 0.1) < 1e-9)
    }

    @Test func userPlusSystemIsTotal() throws {
        let usage = try #require(CPUUsage.compute(
            previous: [ticks(5, 7, 100, 1)],
            current: [ticks(25, 17, 180, 3)]
        ))
        #expect(abs(usage.user + usage.system - usage.total) < 1e-9)
    }

    @Test func niceCountsAsUser() throws {
        let usage = try #require(CPUUsage.compute(previous: [ticks(0, 0, 0, 0)], current: [ticks(0, 0, 50, 50)]))
        #expect(usage.user == 0.5)
    }

    @Test func counterWrapAround() throws {
        let usage = try #require(CPUUsage.compute(
            previous: [ticks(UInt32.max - 5, 0, 0)],
            current: [ticks(10, 0, 16)]
        ))
        // User advanced by 16 (wrapping), idle by 16.
        #expect(usage.total == 0.5)
    }

    @Test func zeroDeltaIsZero() throws {
        let same = [ticks(1, 2, 3)]
        let usage = try #require(CPUUsage.compute(previous: same, current: same))
        #expect(usage.total == 0)
        #expect(usage.perCore == [0])
    }

    @Test func differentCoreCountIsNil() {
        #expect(CPUUsage.compute(previous: [ticks(0, 0, 0)], current: [ticks(1, 1, 1), ticks(1, 1, 1)]) == nil)
        #expect(CPUUsage.compute(previous: [], current: []) == nil)
    }
}
