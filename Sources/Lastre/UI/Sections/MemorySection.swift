import Foundation
import ComposableArchitecture
import LastreCore
import LastreFeatures
import SwiftUI

struct MemorySection: View {
    @Bindable var store: StoreOf<MemoryFeature>

    var body: some View {
        MetricRow(
            symbol: "memorychip",
            title: "Memory",
            tint: .purple,
            value: valueText,
            subtitle: pressureText,
            isExpanded: $store.isExpanded.sending(\.setExpanded)
        ) {
            SparklineChart(primary: store.history.values, tint: .purple, yDomain: 0...100)
        } detail: {
            if let stats = store.stats {
                MemoryDetail(stats: stats)
            }
        }
    }

    private var valueText: Text {
        guard let stats = store.stats else { return Text(verbatim: "–") }
        return Text(verbatim: "\(Self.used(stats.used)) / \(Self.total(stats.total))")
    }

    private var pressureText: Text? {
        guard let pressure = store.pressure else { return nil }
        let state: Text
        switch pressure {
        case .normal: state = Text("Normal", bundle: .module).foregroundStyle(.readableGreen)
        case .warning: state = Text("Warning", bundle: .module).foregroundStyle(.readableYellow)
        case .critical: state = Text("Critical", bundle: .module).foregroundStyle(.red)
        }
        return Text("Pressure · \(state)", bundle: .module)
    }

    private static func formatter(includesUnit: Bool) -> ByteCountFormatter {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .memory
        formatter.allowedUnits = .useGB
        formatter.includesUnit = includesUnit
        return formatter
    }

    private static func used(_ bytes: UInt64) -> String {
        formatter(includesUnit: false).string(fromByteCount: Int64(bytes))
    }

    private static func total(_ bytes: UInt64) -> String {
        formatter(includesUnit: true).string(fromByteCount: Int64(bytes))
    }
}

/// Stacked App / Wired / Compressed bar with its legend, plus swap and cached files.
private struct MemoryDetail: View {
    let stats: MemoryStats

    private struct Part: Identifiable {
        let id: String
        let name: LocalizedStringKey
        let bytes: UInt64
        let color: Color
    }

    private var parts: [Part] {
        [
            Part(id: "app", name: "App", bytes: stats.app, color: .blue),
            Part(id: "wired", name: "Wired", bytes: stats.wired, color: .readableOrange),
            Part(id: "compressed", name: "Compressed", bytes: stats.compressed, color: .pink),
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { proxy in
                let total = max(Double(stats.total), 1)
                HStack(spacing: 0) {
                    ForEach(parts) { part in
                        part.color.frame(width: proxy.size.width * Double(part.bytes) / total)
                    }
                    Spacer(minLength: 0)
                }
                .background(.quaternary)
                .clipShape(Capsule())
            }
            .frame(height: 8)

            HStack(spacing: 12) {
                ForEach(parts) { part in
                    HStack(spacing: 4) {
                        Circle().fill(part.color).frame(width: 7, height: 7)
                        Text(part.name, bundle: .module)
                        Text(Self.bytes(part.bytes))
                    }
                }
            }
            .font(.caption)
            .lineLimit(1)

            Text("Swap \(Self.bytes(stats.swapUsed)) · Cached files \(Self.bytes(stats.cached))", bundle: .module)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private static func bytes(_ value: UInt64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .memory
        formatter.allowedUnits = [.useMB, .useGB]
        return formatter.string(fromByteCount: Int64(value))
    }
}
