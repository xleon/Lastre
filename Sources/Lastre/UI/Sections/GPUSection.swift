import LastreCore
import SwiftUI

struct GPUSection: View {
    @Environment(AppModel.self) private var app
    @State private var model = GPUModel()

    var body: some View {
        content
            .task { await app.sampler.attach(model) }
    }

    @ViewBuilder
    private var content: some View {
        if model.isAvailable {
            MetricRow(
                symbol: "cube",
                title: "GPU",
                tint: .red,
                value: Text((model.utilization ?? 0).formatted(.percent.precision(.fractionLength(0)))),
                subtitle: Text("Device utilization", bundle: .module)
            ) {
                SparklineChart(primary: model.history.values, tint: .red, yDomain: 0...100)
            }
        }
    }
}
