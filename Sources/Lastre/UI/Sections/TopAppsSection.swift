import AppKit
import ComposableArchitecture
import Foundation
import LastreFeatures
import SwiftUI

struct TopAppsSection: View {
    @Bindable var store: StoreOf<TopAppsFeature>

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.snappy) { _ = store.send(.setExpanded(!store.isExpanded)) }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "list.number")
                        .font(.system(size: 16))
                        .foregroundStyle(.readableMint)
                    Text("Top apps", bundle: .lastre)
                        .font(.headline)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(store.isExpanded ? 90 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if store.isExpanded {
                VStack(alignment: .leading, spacing: 8) {
                    Picker(selection: $store.metric.sending(\.setMetric)) {
                        Text("CPU", bundle: .lastre).tag(TopAppsFeature.Metric.cpu)
                        Text("Memory", bundle: .lastre).tag(TopAppsFeature.Metric.memory)
                    } label: {
                        EmptyView()
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()

                    ForEach(store.rows) { row in
                        AppRow(row: row, metric: store.metric)
                    }

                    if store.denied > 0 {
                        Text("\(store.denied) system processes not shown (they need admin access)", bundle: .lastre)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .transition(.opacity)
            }
        }
    }
}

private struct AppRow: View {
    let row: TopAppsFeature.Row
    let metric: TopAppsFeature.Metric

    var body: some View {
        HStack(spacing: 8) {
            Image(nsImage: icon)
                .resizable()
                .frame(width: 16, height: 16)
            Text(verbatim: row.name)
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(verbatim: valueText)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .font(.callout)
    }

    private var icon: NSImage {
        if let path = row.bundlePath { return NSWorkspace.shared.icon(forFile: path) }
        return NSWorkspace.shared.icon(for: .unixExecutable)
    }

    private var valueText: String {
        switch metric {
        case .cpu:
            return row.cpu.formatted(.percent.precision(.fractionLength(1)))
        case .memory:
            let formatter = ByteCountFormatter()
            formatter.countStyle = .memory
            formatter.allowedUnits = [.useMB, .useGB]
            return formatter.string(fromByteCount: Int64(row.memory))
        }
    }
}
