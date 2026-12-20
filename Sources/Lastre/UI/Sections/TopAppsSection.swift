import ComposableArchitecture
import LastreFeatures
import SwiftUI

struct TopAppsSection: View {
    let store: StoreOf<TopAppsFeature>

    var body: some View {
        SectionPlaceholder(title: "Top apps")
    }
}
