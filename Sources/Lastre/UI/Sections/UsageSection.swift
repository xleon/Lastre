import ComposableArchitecture
import LastreCore
import LastreFeatures
import SwiftUI

/// A subscription usage block ("Claude", ...): one bar per limit window with its reset time.
/// The popover only draws it when there is data or a transient read failure.
struct UsageSection: View {
    let store: StoreOf<SubscriptionUsageFeature>
    let title: LocalizedStringKey
    /// Bar color below the warning level.
    let color: Color
    /// Shown under "No usage data" after a failed read.
    let failureText: LocalizedStringKey

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: title)
            if let usage = store.usage {
                // Re-evaluated every minute so "resets in" advances without a new read.
                TimelineView(.everyMinute) { context in
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(usage.windows.enumerated()), id: \.offset) { _, window in
                            UsageRow(window: window, color: color, now: context.date)
                        }
                    }
                    // Stale data after a failed refresh.
                    .opacity(store.failure == nil ? 1 : 0.6)
                }
            } else {
                noData
            }
        }
    }

    private var noData: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("No usage data", bundle: .lastre)
                .font(.callout)
            Text(failureText, bundle: .lastre)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

private struct UsageRow: View {
    let window: SubscriptionUsage.Window
    let color: Color
    let now: Date

    /// A window whose reset has passed is stale until the next read: draw it empty.
    private var activeWindow: SubscriptionUsage.Window? {
        guard let resetsAt = window.resetsAt, resetsAt > now else { return nil }
        return window
    }

    private var tint: Color {
        guard let window = activeWindow else { return color }
        switch UsageLevel(percent: window.percent) {
        case .normal: return color
        case .warning: return .readableYellow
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
        switch window.kind {
        case .session: Text("Session (5 h)", bundle: .lastre)
        case .week: Text("Week", bundle: .lastre)
        case .month: Text("Month", bundle: .lastre)
        case let .days(count): Text("\(count) d", bundle: .lastre)
        }
    }

    private var percent: Text {
        guard let window = activeWindow else { return Text(verbatim: "—") }
        return Text(window.percent / 100, format: .percent.precision(.fractionLength(0)))
    }

    private var reset: Text {
        guard let resetsAt = activeWindow?.resetsAt else { return Text(verbatim: "—") }
        switch window.resetStyle {
        case .countdown:
            let remaining = Duration.seconds(max(resetsAt.timeIntervalSince(now), 0))
            let time = remaining.formatted(
                .units(allowed: [.hours, .minutes], width: .narrow, zeroValueUnits: .hide))
            return Text("resets in \(time)", bundle: .lastre)
        case .dayAndTime:
            let date = resetsAt.formatted(Date.FormatStyle().weekday(.abbreviated).hour().minute())
            return Text("resets \(date)", bundle: .lastre)
        case .date:
            let date = resetsAt.formatted(Date.FormatStyle().month(.abbreviated).day())
            return Text("resets \(date)", bundle: .lastre)
        }
    }
}
