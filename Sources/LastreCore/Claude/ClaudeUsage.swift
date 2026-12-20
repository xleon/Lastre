import Foundation

/// Usage of the Claude subscription limits that Lastre shows.
public struct ClaudeUsage: Sendable, Equatable {
    public struct Window: Sendable, Equatable {
        /// 0...100.
        public var percent: Double
        public var resetsAt: Date?

        public init(percent: Double, resetsAt: Date?) {
            self.percent = min(max(percent, 0), 100)
            self.resetsAt = resetsAt
        }
    }

    /// The 5-hour session.
    public var session: Window?
    /// The weekly limit across all models.
    public var week: Window?

    public init(session: Window?, week: Window?) {
        self.session = session
        self.week = week
    }
}

public enum ClaudeUsageFailure: Error, Sendable, Equatable {
    /// `claude` was not found.
    case notInstalled
    /// No usage report: not signed in, an API account or a plan without limits.
    case unavailable
    /// Non-zero exit code, timeout or unreadable output.
    case failed
}

public enum ClaudeUsageLevel: Sendable, Equatable {
    case normal, warning, critical

    public init(percent: Double) {
        if percent >= 90 { self = .critical } else if percent >= 75 { self = .warning } else { self = .normal }
    }
}
