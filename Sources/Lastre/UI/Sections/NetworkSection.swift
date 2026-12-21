import ComposableArchitecture
import LastreFeatures
import SwiftUI

struct NetworkSection: View {
    let store: StoreOf<NetworkFeature>

    var body: some View {
        MetricRow(
            symbol: "network",
            title: "Network",
            tint: .readableCyan,
            value: down,
            subtitle: up
        ) {
            SparklineChart(
                primary: store.downHistory.values,
                secondary: store.upHistory.values,
                tint: .readableCyan
            )
        }
    }

    // Verbatim: arrows, dash and "/s" are the same in every language, and the catalog's symbol
    // generation rejects keys made only of those characters.
    private var down: Text {
        guard let rate = store.down else { return Text(verbatim: "—") }
        return Text(verbatim: "↓ \(Self.format(rate))/s")
    }

    private var up: Text? {
        guard let rate = store.up else { return nil }
        return Text(verbatim: "↑ \(Self.format(rate))/s")
    }

    private static func format(_ bytesPerSecond: Double) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytesPerSecond), countStyle: .file)
    }
}
