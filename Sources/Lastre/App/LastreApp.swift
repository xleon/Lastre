import ComposableArchitecture
import LastreFeatures
import SwiftUI

@main
struct LastreApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    @MainActor static let store = Store(initialState: AppFeature.State()) {
        AppFeature()
    } withDependencies: {
        $0.folderPicker = .appKit
    }

    init() {
        Self.store.send(.appLaunched)
    }

    var body: some Scene {
        MenuBarExtra {
            PopoverView(store: Self.store)
        } label: {
            MenuBarLabel(store: Self.store)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(store: Self.store.scope(state: \.settings, action: \.settings))
        }
    }
}
