import ComposableArchitecture
import LastreFeatures
import SwiftUI

struct WiFiSection: View {
    let store: StoreOf<WiFiFeature>

    var body: some View {
        SectionPlaceholder(title: "Wi-Fi")
    }
}
