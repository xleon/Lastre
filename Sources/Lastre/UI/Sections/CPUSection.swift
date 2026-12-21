import ComposableArchitecture
import LastreCore
import LastreFeatures
import SwiftUI

struct CPUSection: View {
    @Bindable var store: StoreOf<CPUFeature>

    var body: some View {
        MetricRow(
            symbol: "cpu",
            title: "CPU",
            tint: .blue,
            value: Text((store.usage?.total ?? 0).formatted(.percent.precision(.fractionLength(0)))),
            subtitle: loadText,
            isExpanded: $store.isExpanded.sending(\.setExpanded)
        ) {
            SparklineChart(primary: store.history.values, tint: .blue, yDomain: 0...100)
        } detail: {
            if let usage = store.usage {
                CPUDetail(usage: usage, cores: store.cores ?? [])
            }
        }
    }

    private var loadText: Text? {
        guard let load = store.load else { return nil }
        let format = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(2))
        return Text(
            "Load \(load.one.formatted(format)) · \(load.five.formatted(format)) · \(load.fifteen.formatted(format))",
            bundle: .lastre
        )
    }
}

/// One vertical bar per core (performance first, then efficiency), then the User and System bars.
private struct CPUDetail: View {
    let usage: CPUUsage
    let cores: [CoreKind]

    private var indices: (performance: [Int], efficiency: [Int], other: [Int]) {
        let all = Array(usage.perCore.indices)
        func matching(_ kind: CoreKind) -> [Int] { all.filter { $0 < cores.count && cores[$0] == kind } }
        return (matching(.performance), matching(.efficiency), all.filter { $0 >= cores.count || cores[$0] == .unknown })
    }

    var body: some View {
        let groups = indices
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .bottom, spacing: 16) {
                if !groups.performance.isEmpty {
                    group(groups.performance) { Text("Performance cores · \($0)", bundle: .lastre) }
                }
                if !groups.efficiency.isEmpty {
                    group(groups.efficiency) { Text("Efficiency cores · \($0)", bundle: .lastre) }
                }
                if !groups.other.isEmpty {
                    group(groups.other, label: nil)
                }
            }
            VStack(spacing: 6) {
                bar(Text("User", bundle: .lastre), value: usage.user)
                bar(Text("System", bundle: .lastre), value: usage.system)
            }
        }
    }

    private func group(_ indices: [Int], label: ((Int) -> Text)?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(indices, id: \.self) { index in
                    CoreBar(fraction: usage.perCore[index])
                }
            }
            .frame(height: 36)
            if let label {
                label(indices.count)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func bar(_ title: Text, value: Double) -> some View {
        HStack(spacing: 8) {
            title.font(.caption).frame(width: 60, alignment: .leading)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary)
                    Capsule().fill(.blue).frame(width: proxy.size.width * min(max(value, 0), 1))
                }
            }
            .frame(height: 6)
            Text(value.formatted(.percent.precision(.fractionLength(0))))
                .font(.caption)
                .monospacedDigit()
                .frame(width: 40, alignment: .trailing)
        }
    }
}

private struct CoreBar: View {
    let fraction: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 2).fill(.quaternary)
                RoundedRectangle(cornerRadius: 2).fill(.blue)
                    .frame(height: proxy.size.height * min(max(fraction, 0), 1))
            }
        }
        .frame(width: 10)
    }
}
