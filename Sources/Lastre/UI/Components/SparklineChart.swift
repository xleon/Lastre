import Charts
import SwiftUI

/// History chart for the metric sections: a 1.5 pt line over a gradient area, no axes or grid.
/// The series are right-aligned in a fixed `0..<capacity` X domain so new samples scroll in from the right.
struct SparklineChart: View {
    var primary: [Double]
    var secondary: [Double]? = nil
    var tint: Color
    var yDomain: ClosedRange<Double>? = nil
    var capacity: Int = 60

    private struct Point: Identifiable {
        let id: Int
        let x: Int
        let y: Double
    }

    private func points(_ values: [Double]) -> [Point] {
        let tail = values.suffix(capacity)
        let offset = capacity - tail.count
        return tail.enumerated().map { Point(id: $0.offset, x: offset + $0.offset, y: $0.element) }
    }

    private var resolvedDomain: ClosedRange<Double> {
        if let yDomain { return yDomain }
        let top = (primary + (secondary ?? [])).max() ?? 0
        return 0...max(top, 1)
    }

    var body: some View {
        Chart {
            ForEach(points(primary)) { point in
                AreaMark(x: .value("Time", point.x), y: .value("Value", point.y), series: .value("Series", "primary"))
                    .foregroundStyle(
                        LinearGradient(colors: [tint.opacity(0.35), tint.opacity(0)], startPoint: .top, endPoint: .bottom)
                    )
                    .interpolationMethod(.monotone)
                LineMark(x: .value("Time", point.x), y: .value("Value", point.y), series: .value("Series", "primary"))
                    .foregroundStyle(tint)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.monotone)
            }
            if let secondary {
                ForEach(points(secondary)) { point in
                    LineMark(x: .value("Time", point.x), y: .value("Value", point.y), series: .value("Series", "secondary"))
                        .foregroundStyle(tint.opacity(0.5))
                        .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                        .interpolationMethod(.monotone)
                }
            }
        }
        .chartXScale(domain: 0...(capacity - 1))
        .chartYScale(domain: resolvedDomain)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        // Callers set the size (MetricRow: 120 × 44; Wi-Fi: flexible width). A fixed frame here would
        // overflow a smaller one and draw over the text next to it.
        .clipped()
        .transaction { $0.animation = nil }
    }
}

#Preview {
    let wave = (0..<60).map { 50 + 40 * sin(Double($0) / 6) }
    let other = (0..<40).map { 20 + 15 * cos(Double($0) / 4) }
    SparklineChart(primary: wave, secondary: other, tint: .blue, yDomain: 0...100)
        .frame(width: 120, height: 44)
        .padding()
}
