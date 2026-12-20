import ComposableArchitecture
import LastreFeatures
import SwiftUI

struct ClaudeSection: View {
    let store: StoreOf<ClaudeUsageFeature>

    var body: some View {
        SectionPlaceholder(title: "Claude")
    }
}
