import ComposableArchitecture
import LastreFeatures
import SwiftUI

struct PowerSection: View {
    let store: StoreOf<PowerFeature>

    var body: some View {
        SectionPlaceholder(title: "Power and temperatures")
    }
}
