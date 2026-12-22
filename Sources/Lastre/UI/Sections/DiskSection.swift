import ComposableArchitecture
import LastreCore
import LastreFeatures
import SwiftUI

struct DiskSection: View {
    let store: StoreOf<DiskFeature>

    var body: some View {
        MetricRow(
            symbol: "arrow.up.arrow.down.circle",
            title: "Disk activity",
            tint: .orange,
            value: Text(verbatim: store.rate.map { Self.format($0.total) } ?? "—"),
            subtitle: detail
        ) {
            SparklineChart(
                primary: store.readHistory.values,
                secondary: store.writeHistory.values,
                tint: .orange
            )
        }
    }

    /// One line each: together they don't fit next to the chart in every language.
    private var detail: Text? {
        guard let rate = store.rate else { return nil }
        return Text("Read \(Self.format(rate.read))", bundle: .lastre) + Text(verbatim: "\n")
            + Text("Write \(Self.format(rate.written))", bundle: .lastre)
    }

    private static func format(_ bytesPerSecond: Double) -> String {
        "\(ByteText.file(Int64(bytesPerSecond)))/s"
    }
}
