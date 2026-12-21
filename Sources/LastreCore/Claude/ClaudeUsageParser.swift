import Foundation

/// Parses the stream-json output of `claude -p "/usage"`.
public enum ClaudeUsageParser {
    public static func parse(_ output: Data) -> Result<SubscriptionUsage, UsageFailure> {
        var sawJSON = false
        for line in output.split(separator: UInt8(ascii: "\n")) {
            guard let object = (try? JSONSerialization.jsonObject(with: Data(line))) as? [String: Any] else { continue }
            sawJSON = true
            guard object["type"] as? String == "assistant" else { continue }
            let report = object["usage_report"] ?? (object["message"] as? [String: Any])?["usage_report"]
            guard let report = report as? [String: Any] else { continue }
            return usage(from: report)
        }
        // JSON without a report also hides the section: if `claude` changes its output format, the
        // section disappears instead of showing an error. Accepted; revisit if the format changes.
        return sawJSON ? .failure(.noSubscription) : .failure(.failed)
    }

    private static func usage(from report: [String: Any]) -> Result<SubscriptionUsage, UsageFailure> {
        guard let limits = (report["rate_limits"] as? [String: Any])?["limits"] as? [[String: Any]] else {
            return .failure(.noSubscription)
        }
        func window(_ kind: String, minutes: Int) -> SubscriptionUsage.Window? {
            guard let row = limits.first(where: { $0["kind"] as? String == kind }),
                  let percent = (row["percent"] as? NSNumber)?.doubleValue else { return nil }
            return SubscriptionUsage.Window(
                percent: percent, resetsAt: date(row["resets_at"] as? String), durationMinutes: minutes)
        }
        let windows = [window("session", minutes: 300), window("weekly_all", minutes: 10_080)].compactMap { $0 }
        guard !windows.isEmpty else { return .failure(.noSubscription) }
        return .success(SubscriptionUsage(windows: windows))
    }

    private static func date(_ string: String?) -> Date? {
        guard let string else { return nil }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: string) { return date }
        return ISO8601DateFormatter().date(from: string)
    }
}
