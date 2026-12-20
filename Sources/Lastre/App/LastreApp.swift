import ComposableArchitecture
import LastreFeatures
import SwiftUI

@main
struct LastreApp: App {
    @MainActor static let store = Store(initialState: AppFeature.State()) { AppFeature() }

    init() {
        Self.store.send(.appLaunched)
    }

    var body: some Scene {
        MenuBarExtra {
            PopoverView(store: Self.store)
        } label: {
            MenuBarLabel()
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
        }
    }
}
