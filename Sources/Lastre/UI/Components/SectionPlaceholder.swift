import SwiftUI

/// Stand-in for a section that hasn't been built yet.
struct SectionPlaceholder: View {
    let title: LocalizedStringKey

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title, bundle: .module)
                .font(.headline)
            Text("Coming soon", bundle: .module)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
