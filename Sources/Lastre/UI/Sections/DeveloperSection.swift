import ComposableArchitecture
import LastreFeatures
import SwiftUI

/// The "Development" block: stacks the three cleanup rows.
struct DeveloperSection: View {
    let store: StoreOf<DeveloperFeature>

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Development")
            SimulatorsSection()
            DerivedDataSection()
            WorktreesSection()
        }
    }
}
