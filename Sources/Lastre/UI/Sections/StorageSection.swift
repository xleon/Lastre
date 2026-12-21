import ComposableArchitecture
import LastreFeatures
import SwiftUI

struct StorageSection: View {
    let store: StoreOf<StorageFeature>

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "internaldrive")
                    .font(.system(size: 16))
                    .foregroundStyle(.readableOrange)
                Text("Storage", bundle: .lastre)
                    .font(.headline)
                Spacer(minLength: 8)
                if let usage = store.usage {
                    Text("\(Self.bytes(usage.available)) free", bundle: .lastre)
                        .font(.headline.bold())
                        .monospacedDigit()
                }
            }
            if let usage = store.usage {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.quaternary)
                        Capsule().fill(.readableOrange)
                            .frame(width: proxy.size.width * usage.fraction)
                    }
                }
                .frame(height: 8)
                HStack {
                    Text("\(Self.bytes(usage.used)) used", bundle: .lastre)
                    Spacer(minLength: 8)
                    Text("\(Self.bytes(usage.total)) total", bundle: .lastre)
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            }
        }
    }

    /// Decimal bytes, as Finder shows them (docs/DESIGN.md).
    private static func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }
}
