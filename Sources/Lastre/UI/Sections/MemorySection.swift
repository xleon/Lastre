import Foundation
import LastreCore
import SwiftUI

struct MemorySection: View {
    @Environment(AppModel.self) private var appModel
    @State private var model = MemoryModel()
    @State private var isExpanded = false

    var body: some View {
        MetricRow(
            symbol: "memorychip",
            title: "Memory",
            tint: .purple,
            value: valueText,
            subtitle: pressureText,
            isExpanded: $isExpanded
        ) {
            SparklineChart(primary: model.history.values, tint: .purple, yDomain: 0...100)
        } detail: {
            if let stats = model.stats {
                MemoryDetail(stats: stats)
            }
        }
        .task { await appModel.sampler.attach(model) }
    }

    private var valueText: Text {
        guard let stats = model.stats else { return Text(verbatim: "–") }
        return Text(verbatim: "\(Self.used(stats.used)) / \(Self.total(stats.total))")
    }

    private var pressureText: Text? {
        guard let pressure = model.pressure else { return nil }
        let state: Text
        switch pressure {
        case .normal: state = Text("Normal", bundle: .module).foregroundStyle(.green)
        case .warning: state = Text("Warning", bundle: .module).foregroundStyle(.yellow)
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
            Part(id: "wired", name: "Wired", bytes: stats.wired, color: .orange),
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
