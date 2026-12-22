import ComposableArchitecture
import LastreCore
import LastreFeatures
import SwiftUI

/// The Build folders row of the Development block. Hidden while there is no usable repositories
/// folder: the Worktrees row already offers to choose one.
struct BuildFoldersSection: View {
    let store: StoreOf<CleanupSectionFeature>
    let reposFolder: URL?

    var body: some View {
        if let reposFolder, ReposFolderValidator.validate(reposFolder) == nil {
            CleanupRow(
                store: store,
                symbol: "wrench.and.screwdriver",
                title: Text("Build folders", bundle: .lastre),
                tint: .readableCyan
            ) { category in
                switch category {
                case BuildFoldersScanner.staleCategory:
                    CleanupCategoryPresentation(title: Text("Not used in the last 2 weeks", bundle: .lastre))
                default:
                    CleanupCategoryPresentation(
                        title: Text("Used in the last 2 weeks", bundle: .lastre),
                        cost: Text("The next build will be a full one", bundle: .lastre))
                }
            }
        }
    }
}
