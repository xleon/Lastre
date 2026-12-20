import ComposableArchitecture
import LastreFeatures
import SwiftUI

struct CPUSection: View {
    let store: StoreOf<CPUFeature>

    var body: some View {
        SectionPlaceholder(title: "CPU")
    }
}
