import ComposableArchitecture
import LastreFeatures
import SwiftUI

/// The DerivedData row of the Development block. The scanning and the deletion live in
/// `DerivedDataScanner`; this only names the categories and says what deleting them costs.
struct DerivedDataSection: View {
    let store: StoreOf<CleanupSectionFeature>

    var body: some View {
        CleanupRow(
            store: store,
            symbol: "hammer",
            title: Text("DerivedData", bundle: .module),
            tint: .brown
        ) { category in
            switch category {
            case "orphan_dd": CleanupCategoryPresentation(title: Text("DerivedData of deleted projects", bundle: .module))
            case "caches": CleanupCategoryPresentation(title: Text("Shared build & package caches", bundle: .module))
            default:
                CleanupCategoryPresentation(
                    title: Text("DerivedData of existing projects", bundle: .module),
                    cost: Text("The next build will be a full one", bundle: .module))
            }
        }
    }
}
