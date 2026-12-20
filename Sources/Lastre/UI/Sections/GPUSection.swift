import ComposableArchitecture
import LastreFeatures
import SwiftUI

struct GPUSection: View {
    let store: StoreOf<GPUFeature>

    var body: some View {
        if store.isAvailable {
            MetricRow(
                symbol: "cube",
                title: "GPU",
                tint: .red,
                value: Text((store.utilization ?? 0).formatted(.percent.precision(.fractionLength(0)))),
                subtitle: Text("Device utilization", bundle: .module)
            ) {
                SparklineChart(primary: store.history.values, tint: .red, yDomain: 0...100)
            }
        }
    }
}
