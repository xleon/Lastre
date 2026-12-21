import Foundation

/// Parses the JSON-RPC responses of `codex app-server` that tell the plan and its rate limits.
public enum CodexUsageParser {
    /// Reads the response to `account/read`: `true` for a ChatGPT sign-in, `false` for no account, an API key
    /// or any other kind of account, which have no subscription limits to show.
    public static func isChatGPTAccount(_ response: Data) -> Result<Bool, UsageFailure> {
        switch result(of: response) {
        case .failure(let failure): return .failure(failure)
        case .success(let result):
            guard result.keys.contains("account") else { return .failure(.failed) }
            let account = result["account"] as? [String: Any]
            return .success(account?["type"] as? String == "chatgpt")
        }
    }

    /// Reads the response to `account/rateLimits/read`. Windows without a length are dropped.
    public static func parse(_ response: Data) -> Result<SubscriptionUsage, UsageFailure> {
        switch result(of: response) {
        case .failure(let failure): return .failure(failure)
        case .success(let result):
            guard let limits = result["rateLimits"] as? [String: Any] else { return .failure(.failed) }
            let windows = ["primary", "secondary"].compactMap { window(limits[$0] as? [String: Any]) }
            guard !windows.isEmpty else { return .failure(.noSubscription) }
            return .success(SubscriptionUsage(windows: windows))
        }
    }

    /// The `result` object of a JSON-RPC response; an `error`, a missing result or garbage is `.failed`.
    private static func result(of response: Data) -> Result<[String: Any], UsageFailure> {
        guard let object = (try? JSONSerialization.jsonObject(with: response)) as? [String: Any],
              object["error"] == nil,
              let result = object["result"] as? [String: Any] else { return .failure(.failed) }
        return .success(result)
    }

    private static func window(_ row: [String: Any]?) -> SubscriptionUsage.Window? {
        guard let row,
              let percent = (row["usedPercent"] as? NSNumber)?.doubleValue,
              let minutes = (row["windowDurationMins"] as? NSNumber)?.intValue, minutes > 0 else { return nil }
        let resetsAt = (row["resetsAt"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) }
        return SubscriptionUsage.Window(percent: percent, resetsAt: resetsAt, durationMinutes: minutes)
    }
}
