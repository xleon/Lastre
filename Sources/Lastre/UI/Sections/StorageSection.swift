import LastreCore
import SwiftUI

struct StorageSection: View {
    @Environment(AppModel.self) private var app
    @State private var model = StorageModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "internaldrive")
                    .font(.system(size: 16))
                    .foregroundStyle(.orange)
                Text("Storage", bundle: .module)
                    .font(.headline)
                Spacer(minLength: 8)
                if let usage = model.usage {
                    Text("\(Self.bytes(usage.available)) free", bundle: .module)
                        .font(.headline.bold())
                        .monospacedDigit()
                }
            }
            if let usage = model.usage {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.quaternary)
                        Capsule().fill(.orange)
                            .frame(width: proxy.size.width * usage.fraction)
                    }
                }
                .frame(height: 8)
                HStack {
                    Text("\(Self.bytes(usage.used)) used", bundle: .module)
                    Spacer(minLength: 8)
                    Text("\(Self.bytes(usage.total)) total", bundle: .module)
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            }
        }
        .task { await app.sampler.attach(model) }
    }

    /// Decimal bytes, as Finder shows them (docs/DESIGN.md).
    private static func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }
}
