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
            title: Text("DerivedData", bundle: .lastre),
            tint: .brown
        ) { category in
            switch category {
            case "orphan_dd": CleanupCategoryPresentation(title: Text("DerivedData of deleted projects", bundle: .lastre))
            case "caches": CleanupCategoryPresentation(title: Text("Shared build & package caches", bundle: .lastre))
            default:
                CleanupCategoryPresentation(
                    title: Text("DerivedData of existing projects", bundle: .lastre),
                    cost: Text("The next build will be a full one", bundle: .lastre))
            }
        }
    }
}
