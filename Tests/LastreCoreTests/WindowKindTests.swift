import Testing
@testable import LastreCore

struct WindowKindTests {
    @Test func knownDurationsHaveNames() {
        #expect(WindowKind(durationMinutes: 300) == .session)
        #expect(WindowKind(durationMinutes: 10_080) == .week)
        #expect(WindowKind(durationMinutes: 43_200) == .month)
    }

    @Test func otherDurationsCountDays() {
        #expect(WindowKind(durationMinutes: 1_440) == .days(1))
        #expect(WindowKind(durationMinutes: 4_320) == .days(3))
        #expect(WindowKind(durationMinutes: 129_600) == .days(90))
        // Never "0 d": short odd windows round up to a day.
        #expect(WindowKind(durationMinutes: 90) == .days(1))
    }

    @Test func resetStyleFollowsTheDuration() {
        #expect(ResetStyle(durationMinutes: 300) == .countdown)
        #expect(ResetStyle(durationMinutes: 1_439) == .countdown)
        #expect(ResetStyle(durationMinutes: 1_440) == .dayAndTime)
        #expect(ResetStyle(durationMinutes: 10_080) == .dayAndTime)
        #expect(ResetStyle(durationMinutes: 10_081) == .date)
        #expect(ResetStyle(durationMinutes: 43_200) == .date)
    }

    @Test func windowDerivesKindAndStyle() {
        let window = SubscriptionUsage.Window(percent: 5, resetsAt: nil, durationMinutes: 43_200)
        #expect(window.kind == .month)
        #expect(window.resetStyle == .date)
    }
}
