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

    /// Whether the app runs from a `.app` bundle, so it can relaunch itself (not under `swift run`).
    static var canRelaunch: Bool { Bundle.main.bundleURL.pathExtension == "app" }

    /// Quits and opens the app again once this process is gone. The path goes as `$0`, so it needs no quoting.
    static func relaunch() {
        let pid = ProcessInfo.processInfo.processIdentifier
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = [
            "-c", "while kill -0 \(pid) 2>/dev/null; do sleep 0.2; done; /usr/bin/open \"$0\"",
            Bundle.main.bundleURL.path,
        ]
        try? task.run()
        NSApplication.shared.terminate(nil)
    }

    /// An `LSUIElement` app doesn't bring its windows to the front unless it activates first.
    static func openSettings(_ action: OpenSettingsAction) {
        NSApp.activate()
        action()
    }
}
