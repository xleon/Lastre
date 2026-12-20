import SwiftUI

/// The "Development" block: stacks the three cleanup rows.
struct DeveloperSection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Development")
            SimulatorsSection()
            DerivedDataSection()
            WorktreesSection()
        }
    }
}
