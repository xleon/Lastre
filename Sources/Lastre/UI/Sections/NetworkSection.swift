import LastreCore
import SwiftUI

struct NetworkSection: View {
    @Environment(AppModel.self) private var app
    @State private var network = NetworkModel()

    var body: some View {
        MetricRow(
            symbol: "network",
            title: "Network",
            tint: .cyan,
            value: down,
            subtitle: up
        ) {
            SparklineChart(
                primary: network.downHistory.values,
                secondary: network.upHistory.values,
                tint: .cyan
            )
        }
        .task { await app.sampler.attach(network) }
    }

    // Verbatim: arrows, dash and "/s" are the same in every language, and the catalog's symbol
    // generation rejects keys made only of those characters.
    private var down: Text {
        guard let rate = network.down else { return Text(verbatim: "—") }
        return Text(verbatim: "↓ \(Self.format(rate))/s")
    }

    private var up: Text? {
        guard let rate = network.up else { return nil }
        return Text(verbatim: "↑ \(Self.format(rate))/s")
    }

    private static func format(_ bytesPerSecond: Double) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytesPerSecond), countStyle: .file)
    }
}
