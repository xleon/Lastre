import ComposableArchitecture
import LastreCore
import LastreFeatures
import SwiftUI

/// The "Development" block: header with the reclaimable total and a refresh button, then one
/// collapsible row per registered cleanup section.
struct DeveloperSection: View {
    let store: StoreOf<DeveloperFeature>

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Development") {
                HStack(spacing: 8) {
                    if store.totalReclaimable > 0 {
                        Text("\(Self.bytes(store.totalReclaimable)) reclaimable", bundle: .lastre)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    Button {
                        store.send(.refreshTapped)
                    } label: {
                        SpinningSymbol(systemName: "arrow.clockwise", isSpinning: store.isScanning)
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .help(Text("Refresh", bundle: .lastre))
                    .accessibilityLabel(Text("Refresh", bundle: .lastre))
                }
            }
            ForEach(store.scope(state: \.sections, action: \.sections)) { section in
                row(for: section)
            }
        }
    }

    /// Each cleanup section adds a case here when it registers its scanner.
    @ViewBuilder
    private func row(for section: StoreOf<CleanupSectionFeature>) -> some View {
        switch section.state.id {
        case SimulatorScanner.id:
            SimulatorsSection(store: section)
        case BuildFoldersScanner.scannerID:
            BuildFoldersSection(store: section, reposFolder: store.reposFolder)
        case WorktreesScanner.scannerID:
            WorktreesSection(store: section, reposFolder: store.reposFolder)
        case DerivedDataScanner.id:
            DerivedDataSection(store: section)
        case AndroidScanner.id:
            AndroidSection(store: section)
        case PackageCachesScanner.id:
            PackageCachesSection(store: section)
        default:
            // The debug scanner (`LASTRE_FAKE_CLEANUP=1`): canned data, verbatim text.
            CleanupRow(
                store: section,
                symbol: "externaldrive",
                title: Text(verbatim: "Fake cleanup"),
                tint: .readableTeal
            ) { category in
                switch category {
                case "fake.safe": CleanupCategoryPresentation(title: Text(verbatim: "Safe to delete"))
                default: CleanupCategoryPresentation(
                    title: Text(verbatim: "Review first"), cost: Text(verbatim: "The next build will be a full one"))
                }
            }
        }
    }

    private static func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }
}
