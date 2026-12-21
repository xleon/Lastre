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
            title: Text("Simulators", bundle: .lastre),
            tint: .indigo,
            toolMissingText: Text("Requires Xcode", bundle: .lastre)
        ) { category in
            switch category {
            case "dead": CleanupCategoryPresentation(title: Text("Data of reinstalled apps", bundle: .lastre))
            case "logs": CleanupCategoryPresentation(title: Text("Simulator logs", bundle: .lastre))
            case "previews": CleanupCategoryPresentation(title: Text("SwiftUI preview simulators", bundle: .lastre))
            case "unavailable": CleanupCategoryPresentation(title: Text("Simulators without a runtime", bundle: .lastre))
            case "erase":
                CleanupCategoryPresentation(
                    title: Text("Erase large simulators", bundle: .lastre),
                    cost: Text("Wipes app data and sign-in", bundle: .lastre))
            default:
                CleanupCategoryPresentation(
                    title: Text("Old simulator runtimes", bundle: .lastre),
                    cost: Text("About 8 GB to download again", bundle: .lastre))
            }
        }
    }
}
