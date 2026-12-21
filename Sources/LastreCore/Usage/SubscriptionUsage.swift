import Foundation

/// The agents whose subscription usage Lastre can read.
public enum Agent: String, CaseIterable, Sendable, Equatable {
    case claude
    case codex
}

/// Usage of an agent's subscription limits: one window per limit the plan has.
public struct SubscriptionUsage: Sendable, Equatable {
    public struct Window: Sendable, Equatable {
        /// 0...100.
        public var percent: Double
        public var resetsAt: Date?
        /// Length of the limit's window, which tells what to call it and how to show its reset.
        public var durationMinutes: Int

        public init(percent: Double, resetsAt: Date?, durationMinutes: Int) {
            self.percent = min(max(percent, 0), 100)
            self.resetsAt = resetsAt
            self.durationMinutes = durationMinutes
        }

        public var kind: WindowKind { WindowKind(durationMinutes: durationMinutes) }
        public var resetStyle: ResetStyle { ResetStyle(durationMinutes: durationMinutes) }
    }

    public var windows: [Window]

    public init(windows: [Window]) {
        self.windows = windows
    }
}

public enum UsageFailure: Error, Sendable, Equatable {
    /// The agent's CLI was not found.
    case notInstalled
    /// No subscription with limits: not signed in, an API key or a plan without limits.
    case noSubscription
    /// Non-zero exit code, timeout or unreadable output.
    case failed
}

public enum UsageLevel: Sendable, Equatable {
    case normal, warning, critical

    public init(percent: Double) {
        if percent >= 90 { self = .critical } else if percent >= 75 { self = .warning } else { self = .normal }
    }
}

/// What a limit's window is called, from its length.
public enum WindowKind: Sendable, Equatable {
    case session
    case week
    case month
    case days(Int)

    public init(durationMinutes: Int) {
        switch durationMinutes {
        case 300: self = .session
        case 10_080: self = .week
        case 43_200: self = .month
        default: self = .days(max(Int((Double(durationMinutes) / 1_440).rounded()), 1))
        }
    }
}

/// How a window's reset time is shown.
public enum ResetStyle: Sendable, Equatable {
    /// "resets in 1 h 20 min".
    case countdown
    /// "resets Mon 09:00".
    case dayAndTime
    /// "resets Jan 5".
    case date

    public init(durationMinutes: Int) {
        if durationMinutes < 1_440 {
            self = .countdown
        } else if durationMinutes <= 10_080 {
            self = .dayAndTime
        } else {
            self = .date
        }
    }
}
