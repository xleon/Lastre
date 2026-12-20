import ComposableArchitecture
import LastreFeatures
import SwiftUI

/// The iOS Simulators row of the Development block. The scanning and the deletion live in
/// `SimulatorScanner`; this only names the categories and says what erasing them costs.
struct SimulatorsSection: View {
    let store: StoreOf<CleanupSectionFeature>

    var body: some View {
        CleanupRow(
            store: store,
            symbol: "iphone",
            title: Text("Simulators", bundle: .module),
            tint: .indigo,
            toolMissingText: Text("Requires Xcode", bundle: .module)
        ) { category in
            switch category {
            case "dead": CleanupCategoryPresentation(title: Text("Data of reinstalled apps", bundle: .module))
            case "logs": CleanupCategoryPresentation(title: Text("Simulator logs", bundle: .module))
            case "previews": CleanupCategoryPresentation(title: Text("SwiftUI preview simulators", bundle: .module))
            case "unavailable": CleanupCategoryPresentation(title: Text("Simulators without a runtime", bundle: .module))
            case "erase":
                CleanupCategoryPresentation(
                    title: Text("Erase large simulators", bundle: .module),
                    cost: Text("Wipes app data and sign-in", bundle: .module))
            default:
                CleanupCategoryPresentation(
                    title: Text("Old simulator runtimes", bundle: .module),
                    cost: Text("About 8 GB to download again", bundle: .module))
            }
        }
    }
}
