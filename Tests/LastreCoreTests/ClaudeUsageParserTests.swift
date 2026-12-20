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

    private func parse(_ lines: [String]) -> Result<ClaudeUsage, ClaudeUsageFailure> {
        ClaudeUsageParser.parse(Data(lines.joined(separator: "\n").utf8))
    }

    @Test func takesSessionAndWeeklyAllOnly() throws {
        let result = parse([
            "{\"type\":\"system\",\"subtype\":\"init\"}",
            report([row("session", 12.5), row("weekly_all", 40), row("weekly_scoped", 99), row("weekly_scoped", 98)]),
            "{\"type\":\"result\"}",
        ])
        let usage = try result.get()
        #expect(usage.session?.percent == 12.5)
        #expect(usage.week?.percent == 40)
    }

    @Test func onlySessionLeavesWeekNil() throws {
        let usage = try parse([report([row("session", 10)])]).get()
        #expect(usage.session != nil)
        #expect(usage.week == nil)
    }

    @Test func nullRateLimitsIsUnavailable() {
        let line = "{\"type\":\"assistant\",\"usage_report\":{\"rate_limits\":null}}"
        #expect(parse([line]) == .failure(.unavailable))
    }

    @Test func noReportIsUnavailable() {
        #expect(parse(["{\"type\":\"system\"}", "{\"type\":\"result\"}"]) == .failure(.unavailable))
    }

    @Test func noSessionNorWeekIsUnavailable() {
        #expect(parse([report([row("weekly_scoped", 5), row("mystery", 1)])]) == .failure(.unavailable))
    }

    @Test func skipsGarbageLines() throws {
        let usage = try parse(["warning: not json", "", report([row("session", 3)])]).get()
        #expect(usage.session?.percent == 3)
    }

    @Test func acceptsReportInsideMessage() throws {
        let usage = try parse([report([row("weekly_all", 7)], nested: true)]).get()
        #expect(usage.week?.percent == 7)
    }

    @Test func parsesResetDates() throws {
        let with = try parse([report([row("session", 1, resets: "2030-01-01T10:00:00.500Z")])]).get()
        #expect(with.session?.resetsAt == Date(timeIntervalSince1970: 1_893_492_000.5))
        let without = try parse([report([row("session", 1, resets: "2030-01-01T10:00:00Z")])]).get()
        #expect(without.session?.resetsAt == Date(timeIntervalSince1970: 1_893_492_000))
        let null = try parse([report([row("session", 1, resets: nil)])]).get()
        #expect(null.session?.resetsAt == nil)
        let bad = try parse([report([row("session", 1, resets: "tomorrow")])]).get()
        #expect(bad.session?.resetsAt == nil)
    }

    @Test func clampsPercent() throws {
        let usage = try parse([report([row("session", 104), row("weekly_all", -3)])]).get()
        #expect(usage.session?.percent == 100)
        #expect(usage.week?.percent == 0)
    }

    @Test func emptyOrNonJSONOutputFails() {
        #expect(ClaudeUsageParser.parse(Data()) == .failure(.failed))
        #expect(parse(["hello", "world"]) == .failure(.failed))
    }

    @Test func levelThresholds() {
        #expect(ClaudeUsageLevel(percent: 74.9) == .normal)
        #expect(ClaudeUsageLevel(percent: 75) == .warning)
        #expect(ClaudeUsageLevel(percent: 89.9) == .warning)
        #expect(ClaudeUsageLevel(percent: 90) == .critical)
    }
}
