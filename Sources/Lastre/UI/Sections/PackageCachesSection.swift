import ComposableArchitecture
import LastreFeatures
import SwiftUI

/// The Package caches row of the Development block. The scanning and the locks live in
/// `PackageCachesScanner`; this only names the categories and says what deleting them costs.
struct PackageCachesSection: View {
    let store: StoreOf<CleanupSectionFeature>

    var body: some View {
        CleanupRow(
            store: store,
            symbol: "shippingbox",
            title: Text("Package caches", bundle: .lastre),
            tint: .readableYellow
        ) { category in
            switch category {
            case "packages.safe": CleanupCategoryPresentation(title: Text("Downloaded again when needed", bundle: .lastre))
            default:
                CleanupCategoryPresentation(
                    title: Text("Review first", bundle: .lastre),
                    cost: Text("Removes globally activated packages", bundle: .lastre))
            }
        }
    }
}
