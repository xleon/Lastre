import AppKit
import SwiftUI

/// Actions shared by the header menu and the footer.
@MainActor
enum AppActions {
    static func openActivityMonitor() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.ActivityMonitor") else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    static func quit() {
        NSApplication.shared.terminate(nil)
    }

    /// An `LSUIElement` app doesn't bring its windows to the front unless it activates first.
    static func openSettings(_ action: OpenSettingsAction) {
        NSApp.activate()
        action()
    }
}
