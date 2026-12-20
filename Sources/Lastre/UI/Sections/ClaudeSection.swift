import ComposableArchitecture
import LastreCore
import LastreFeatures
import SwiftUI

/// The "Claude" block: session and week usage bars with their reset times.
struct ClaudeSection: View {
    let store: StoreOf<ClaudeUsageFeature>

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "Claude")
            if let failure = store.failure, store.usage == nil {
                noData(failure)
            } else {
                // Re-evaluated every minute so "resets in" advances without a new read.
                TimelineView(.everyMinute) { context in
                    VStack(alignment: .leading, spacing: 8) {
                        UsageRow(kind: .session, window: store.usage?.session, now: context.date)
                        UsageRow(kind: .week, window: store.usage?.week, now: context.date)
                    }
                    // Stale data after a failed refresh.
                    .opacity(store.failure == nil ? 1 : 0.6)
                }
            }
        }
    }

    private func noData(_ failure: ClaudeUsageFailure) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("No usage data", bundle: .module)
                .font(.callout)
            Group {
                switch failure {
                case .notInstalled: Text("Install Claude Code to see your usage", bundle: .module)
                case .unavailable: Text("Sign in to Claude Code with a Claude subscription", bundle: .module)
                case .failed: Text("Couldn't read usage from Claude Code", bundle: .module)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }
}

private struct UsageRow: View {
    enum Kind { case session, week }

    let kind: Kind
    let window: ClaudeUsage.Window?
    let now: Date

    private static let claudeColor = Color(red: 0.851, green: 0.467, blue: 0.341)

    /// A window whose reset has passed is stale until the next read: draw it empty.
    private var activeWindow: ClaudeUsage.Window? {
        guard let window, let resetsAt = window.resetsAt, resetsAt > now else { return nil }
        return window
    }

    private var tint: Color {
        guard let window = activeWindow else { return Self.claudeColor }
        switch ClaudeUsageLevel(percent: window.percent) {
        case .normal: return Self.claudeColor
        case .warning: return .yellow
        case .critical: return .red
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                label
                    .font(.callout)
                Spacer(minLength: 8)
                percent
                    .font(.callout.weight(.medium))
                    .monospacedDigit()
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary)
                    Capsule()
                        .fill(tint)
                        .frame(width: proxy.size.width * (activeWindow?.percent ?? 0) / 100)
                }
            }
            .frame(height: 6)
            reset
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var label: some View {
        switch kind {
        case .session: Text("Session (5 h)", bundle: .module)
        case .week: Text("Week", bundle: .module)
        }
    }

    private var percent: Text {
        guard let window = activeWindow else { return Text(verbatim: "—") }
        return Text(window.percent / 100, format: .percent.precision(.fractionLength(0)))
    }

    private var reset: Text {
        guard let resetsAt = activeWindow?.resetsAt else { return Text(verbatim: "—") }
        switch kind {
        case .session:
            let remaining = Duration.seconds(max(resetsAt.timeIntervalSince(now), 0))
            let time = remaining.formatted(
                .units(allowed: [.hours, .minutes], width: .narrow, zeroValueUnits: .hide))
            return Text("resets in \(time)", bundle: .module)
        case .week:
            let date = resetsAt.formatted(Date.FormatStyle().weekday(.abbreviated).hour().minute())
            return Text("resets \(date)", bundle: .module)
        }
    }
}
