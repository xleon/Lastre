import AppKit
import LastreFeatures

/// Tells the store the app has finished launching, so the first-launch folder picker opens
/// with the app already running (not from `App.init`).
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { @MainActor in
            LastreApp.store.send(.settings(.didFinishLaunching))
            PinnedPanel.shared.restore()
        }
    }
}
