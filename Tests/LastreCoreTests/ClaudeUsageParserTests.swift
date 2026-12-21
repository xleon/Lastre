import Foundation
import Testing
@testable import LastreCore

struct ClaudeUsageParserTests {
    private func row(_ kind: String, _ percent: Double, resets: String? = "2030-01-01T10:00:00Z") -> String {
        let resets = resets.map { "\"\($0)\"" } ?? "null"
        return "{\"kind\":\"\(kind)\",\"percent\":\(percent),\"resets_at\":\(resets),\"severity\":\"ok\",\"is_active\":true}"
    }

    private func report(_ rows: [String], nested: Bool = false) -> String {
        let body = "{\"rate_limits\":{\"limits\":[\(rows.joined(separator: ","))]}}"
        return nested
            ? "{\"type\":\"assistant\",\"message\":{\"usage_report\":\(body)}}"
            : "{\"type\":\"assistant\",\"usage_report\":\(body)}"
    }

    private func parse(_ lines: [String]) -> Result<SubscriptionUsage, UsageFailure> {
        ClaudeUsageParser.parse(Data(lines.joined(separator: "\n").utf8))
    }

    @Test func takesSessionAndWeeklyAllOnly() throws {
        let result = parse([
            "{\"type\":\"system\",\"subtype\":\"init\"}",
            report([row("session", 12.5), row("weekly_all", 40), row("weekly_scoped", 99), row("weekly_scoped", 98)]),
            "{\"type\":\"result\"}",
        ])
        let usage = try result.get()
        #expect(usage.windows.map(\.percent) == [12.5, 40])
        #expect(usage.windows.map(\.durationMinutes) == [300, 10_080])
    }

    @Test func onlySessionYieldsOneWindow() throws {
        let usage = try parse([report([row("session", 10)])]).get()
        #expect(usage.windows.map(\.kind) == [.session])
    }

    @Test func nullRateLimitsIsNoSubscription() {
        let line = "{\"type\":\"assistant\",\"usage_report\":{\"rate_limits\":null}}"
        #expect(parse([line]) == .failure(.noSubscription))
    }

    @Test func noReportIsNoSubscription() {
        #expect(parse(["{\"type\":\"system\"}", "{\"type\":\"result\"}"]) == .failure(.noSubscription))
    }

    @Test func noSessionNorWeekIsNoSubscription() {
        #expect(parse([report([row("weekly_scoped", 5), row("mystery", 1)])]) == .failure(.noSubscription))
    }

    @Test func skipsGarbageLines() throws {
        let usage = try parse(["warning: not json", "", report([row("session", 3)])]).get()
        #expect(usage.windows.first?.percent == 3)
    }

    @Test func acceptsReportInsideMessage() throws {
        let usage = try parse([report([row("weekly_all", 7)], nested: true)]).get()
        #expect(usage.windows.first?.kind == .week)
        #expect(usage.windows.first?.percent == 7)
    }

    @Test func parsesResetDates() throws {
        let with = try parse([report([row("session", 1, resets: "2030-01-01T10:00:00.500Z")])]).get()
        #expect(with.windows.first?.resetsAt == Date(timeIntervalSince1970: 1_893_492_000.5))
        let without = try parse([report([row("session", 1, resets: "2030-01-01T10:00:00Z")])]).get()
        #expect(without.windows.first?.resetsAt == Date(timeIntervalSince1970: 1_893_492_000))
        let null = try parse([report([row("session", 1, resets: nil)])]).get()
        #expect(null.windows.first?.resetsAt == nil)
        let bad = try parse([report([row("session", 1, resets: "tomorrow")])]).get()
        #expect(bad.windows.first?.resetsAt == nil)
    }

    @Test func clampsPercent() throws {
        let usage = try parse([report([row("session", 104), row("weekly_all", -3)])]).get()
        #expect(usage.windows.map(\.percent) == [100, 0])
    }

    @Test func emptyOrNonJSONOutputFails() {
        #expect(ClaudeUsageParser.parse(Data()) == .failure(.failed))
        #expect(parse(["hello", "world"]) == .failure(.failed))
    }

    @Test func levelThresholds() {
        #expect(UsageLevel(percent: 74.9) == .normal)
        #expect(UsageLevel(percent: 75) == .warning)
        #expect(UsageLevel(percent: 89.9) == .warning)
        #expect(UsageLevel(percent: 90) == .critical)
    }
}
