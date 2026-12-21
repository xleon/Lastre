import ComposableArchitecture
import LastreCore
import LastreFeatures
import SwiftUI

/// The Worktrees row of the Development block. It needs the repositories folder from Settings: with
/// none set, or one that can't be used, it offers to choose it instead of scanning.
struct WorktreesSection: View {
    let store: StoreOf<CleanupSectionFeature>
    let reposFolder: URL?

    @Environment(\.openSettings) private var openSettings

    var body: some View {
        if let reposFolder, ReposFolderValidator.validate(reposFolder) == nil {
            CleanupRow(
                store: store,
                symbol: "arrow.triangle.branch",
                title: Text("Worktrees", bundle: .lastre),
                tint: .readableMint
            ) { category in
                switch category {
                case WorktreesScanner.mergedCategory:
                    CleanupCategoryPresentation(title: Text("Merged and clean", bundle: .lastre))
                default:
                    CleanupCategoryPresentation(
                        title: Text("Not merged or with changes", bundle: .lastre),
                        cost: Text("The branch is kept", bundle: .lastre))
                }
            }
        } else {
            chooseFolder
        }
    }

    private var chooseFolder: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.triangle.branch")
                    .font(.system(size: 16))
                    .foregroundStyle(.readableMint)
                Text("Worktrees", bundle: .lastre).font(.headline)
            }
            HStack(alignment: .firstTextBaseline) {
                message
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Button {
                    AppActions.openSettings(openSettings)
                } label: {
                    Text("Choose folder", bundle: .lastre)
                }
                .controlSize(.small)
            }
        }
    }

    @ViewBuilder
    private var message: some View {
        if let reposFolder, ReposFolderValidator.validate(reposFolder) == .missing {
            Text("The repositories folder no longer exists", bundle: .lastre)
        } else {
            Text("Choose the folder where you keep your git repositories", bundle: .lastre)
        }
    }
}
