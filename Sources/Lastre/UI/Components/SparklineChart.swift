import SwiftUI

/// History chart for the metric sections: a 1.5 pt line over a gradient area, no axes or grid.
/// The series are right-aligned in a fixed `0..<capacity` X domain so new samples scroll in from the right.
///
/// Drawn with plain shapes, not Swift Charts: every sample redraws every visible chart, and laying
/// out a `Chart` that often was the app's largest CPU cost.
struct SparklineChart: View {
    var primary: [Double]
    var secondary: [Double]? = nil
    var tint: Color
    /// The secondary line's color; without it, `tint` at half opacity.
    var secondaryTint: Color? = nil
    var yDomain: ClosedRange<Double>? = nil
    var capacity: Int = 60

    private static let stroke = StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)

    private var resolvedDomain: ClosedRange<Double> {
        if let yDomain { return yDomain }
        let top = (primary + (secondary ?? [])).max() ?? 0
        return 0...max(top, 1)
    }

    var body: some View {
        let domain = resolvedDomain
        let line = SparklineShape(values: primary, domain: domain, capacity: capacity)
        ZStack {
            SparklineShape(values: primary, domain: domain, capacity: capacity, isArea: true)
                .fill(LinearGradient(
                    colors: [tint.opacity(0.35), tint.opacity(0)],
                    // The gradient starts at the highest point of the line, not at the top of the chart.
                    startPoint: UnitPoint(x: 0.5, y: line.topFraction),
                    endPoint: .bottom
                ))
            line.stroke(tint, style: Self.stroke)
            if let secondary {
                SparklineShape(values: secondary, domain: domain, capacity: capacity)
                    .stroke(secondaryTint ?? tint.opacity(0.5), style: Self.stroke)
            }
        }
        // Callers set the size (MetricRow: 120 × 44; Wi-Fi: flexible width). A fixed frame here would
        // overflow a smaller one and draw over the text next to it.
        .clipped()
        .transaction { $0.animation = nil }
    }
}

/// A smooth line through the last `capacity` values that never overshoots them (monotone cubic
/// interpolation), or the area between that line and the bottom edge.
private struct SparklineShape: Shape {
    var values: [Double]
    var domain: ClosedRange<Double>
    var capacity: Int
    var isArea = false

    /// Where the highest value sits, from 0 (top edge) to 1 (bottom edge).
    var topFraction: Double {
        1 - fraction(values.suffix(capacity).max() ?? domain.lowerBound)
    }

    private func fraction(_ value: Double) -> Double {
        let span = domain.upperBound - domain.lowerBound
        guard span > 0 else { return 0 }
        return min(max((value - domain.lowerBound) / span, 0), 1)
    }

    func path(in rect: CGRect) -> Path {
        let tail = values.suffix(capacity)
        guard tail.count > 1, capacity > 1 else { return Path() }
        let step = rect.width / CGFloat(capacity - 1)
        let firstX = rect.minX + CGFloat(capacity - tail.count) * step
        let points = tail.enumerated().map { index, value in
            CGPoint(x: firstX + CGFloat(index) * step, y: rect.maxY - fraction(value) * rect.height)
        }
        let slopes = Self.slopes(points, step: step)

        var path = Path()
        path.move(to: points[0])
        for index in 1..<points.count {
            let (from, to) = (points[index - 1], points[index])
            path.addCurve(
                to: to,
                control1: CGPoint(x: from.x + step / 3, y: from.y + slopes[index - 1] * step / 3),
                control2: CGPoint(x: to.x - step / 3, y: to.y - slopes[index] * step / 3)
            )
        }
        if isArea {
            path.addLine(to: CGPoint(x: points[points.count - 1].x, y: rect.maxY))
            path.addLine(to: CGPoint(x: points[0].x, y: rect.maxY))
            path.closeSubpath()
        }
        return path
    }

    /// The tangent at each point: flat at peaks and valleys, the harmonic mean of both sides elsewhere.
    private static func slopes(_ points: [CGPoint], step: CGFloat) -> [CGFloat] {
        guard step > 0 else { return points.map { _ in 0 } }
        let secants = zip(points, points.dropFirst()).map { ($1.y - $0.y) / step }
        return points.indices.map { index in
            if index == 0 { return secants[0] }
            if index == points.count - 1 { return secants[index - 1] }
            let (before, after) = (secants[index - 1], secants[index])
            return before * after > 0 ? 2 * before * after / (before + after) : 0
        }
    }
}

#Preview {
    let wave = (0..<60).map { 50 + 40 * sin(Double($0) / 6) }
    let other = (0..<40).map { 20 + 15 * cos(Double($0) / 4) }
    SparklineChart(primary: wave, secondary: other, tint: .blue, yDomain: 0...100)
        .frame(width: 120, height: 44)
        .padding()
}
