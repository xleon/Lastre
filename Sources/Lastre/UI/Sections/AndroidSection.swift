import ComposableArchitecture
import LastreFeatures
import SwiftUI

/// The Android row of the Development block. The scanning lives in `AndroidScanner`; this only names
/// the categories and says what deleting them costs.
struct AndroidSection: View {
    let store: StoreOf<CleanupSectionFeature>

    var body: some View {
        CleanupRow(
            store: store,
            symbol: "candybarphone",
            title: Text("Android", bundle: .lastre),
            tint: .readableGreen
        ) { category in
            switch category {
            case "android.snapshots":
                CleanupCategoryPresentation(
                    title: Text("Quick Boot snapshots", bundle: .lastre),
                    cost: Text("The next start will be a cold boot", bundle: .lastre))
            case "android.systemImages":
                CleanupCategoryPresentation(title: Text("System images no emulator uses", bundle: .lastre))
            case "android.gradleCache":
                CleanupCategoryPresentation(
                    title: Text("Gradle cache", bundle: .lastre),
                    cost: Text("Downloaded again by the next build", bundle: .lastre))
            case "android.gradleDists":
                CleanupCategoryPresentation(
                    title: Text("Old Gradle versions", bundle: .lastre),
                    cost: Text("Downloaded again by the next build that needs it", bundle: .lastre))
            default:
                CleanupCategoryPresentation(
                    title: Text("NDK versions", bundle: .lastre),
                    cost: Text("Downloaded again by the next build that needs it", bundle: .lastre))
            }
        }
    }
}
