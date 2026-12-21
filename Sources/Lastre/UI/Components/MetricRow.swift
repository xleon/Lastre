import SwiftUI

/// A metric row as in docs/DESIGN.md: colored symbol and title, big value, gray subtitle,
/// chart on the right and an optional expandable detail.
struct MetricRow<Chart: View, Detail: View>: View {
    let symbol: String
    let title: LocalizedStringKey
    let tint: Color
    let value: Text
    var subtitle: Text?
    var isExpanded: Binding<Bool>?
    @ViewBuilder var chart: Chart
    @ViewBuilder var detail: Detail

    init(
        symbol: String,
        title: LocalizedStringKey,
        tint: Color,
        value: Text,
        subtitle: Text? = nil,
        isExpanded: Binding<Bool>? = nil,
        @ViewBuilder chart: () -> Chart,
        @ViewBuilder detail: () -> Detail
    ) {
        self.symbol = symbol
        self.title = title
        self.tint = tint
        self.value = value
        self.subtitle = subtitle
        self.isExpanded = isExpanded
        self.chart = chart()
        self.detail = detail()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let isExpanded {
                Button {
                    withAnimation(.snappy) { isExpanded.wrappedValue.toggle() }
                } label: {
                    summary.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                // Not a disabled button: a disabled one dims the whole row.
                summary
            }

            if isExpanded?.wrappedValue == true {
                detail
                    .transition(.opacity)
            }
        }
    }

    private var summary: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Image(systemName: symbol)
                        .font(.system(size: 16))
                        .foregroundStyle(tint)
                    Text(title, bundle: .lastre)
                        .font(.headline)
                }
                value
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
                if let subtitle {
                    subtitle
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            chart
                .frame(width: 120, height: 44)
            if let isExpanded {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isExpanded.wrappedValue ? 90 : 0))
            }
        }
    }
}

extension MetricRow where Detail == EmptyView {
    init(
        symbol: String,
        title: LocalizedStringKey,
        tint: Color,
        value: Text,
        subtitle: Text? = nil,
        @ViewBuilder chart: () -> Chart
    ) {
        self.init(
            symbol: symbol, title: title, tint: tint, value: value, subtitle: subtitle,
            isExpanded: nil, chart: chart, detail: { EmptyView() }
        )
    }
}
