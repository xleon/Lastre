import Foundation

/// Parses the stream-json output of `claude -p "/usage"`.
public enum ClaudeUsageParser {
    public static func parse(_ output: Data) -> Result<ClaudeUsage, ClaudeUsageFailure> {
        var sawJSON = false
        for line in output.split(separator: UInt8(ascii: "\n")) {
            guard let object = (try? JSONSerialization.jsonObject(with: Data(line))) as? [String: Any] else { continue }
            sawJSON = true
            guard object["type"] as? String == "assistant" else { continue }
            let report = object["usage_report"] ?? (object["message"] as? [String: Any])?["usage_report"]
            guard let report = report as? [String: Any] else { continue }
            return usage(from: report)
        }
        return sawJSON ? .failure(.unavailable) : .failure(.failed)
    }

    private static func usage(from report: [String: Any]) -> Result<ClaudeUsage, ClaudeUsageFailure> {
        guard let limits = (report["rate_limits"] as? [String: Any])?["limits"] as? [[String: Any]] else {
            return .failure(.unavailable)
        }
        func window(_ kind: String) -> ClaudeUsage.Window? {
            guard let row = limits.first(where: { $0["kind"] as? String == kind }),
                  let percent = (row["percent"] as? NSNumber)?.doubleValue else { return nil }
            return ClaudeUsage.Window(percent: percent, resetsAt: date(row["resets_at"] as? String))
        }
        let session = window("session")
        let week = window("weekly_all")
        guard session != nil || week != nil else { return .failure(.unavailable) }
        return .success(ClaudeUsage(session: session, week: week))
    }

    private static func date(_ string: String?) -> Date? {
        guard let string else { return nil }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: string) { return date }
        return ISO8601DateFormatter().date(from: string)
    }
}
