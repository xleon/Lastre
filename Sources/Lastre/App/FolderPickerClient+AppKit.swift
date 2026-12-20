import AppKit
import LastreFeatures

extension FolderPickerClient {
    /// An `NSOpenPanel` that picks one folder. The texts come from this target's catalog.
    static let appKit = FolderPickerClient { current in
        await MainActor.run {
            NSApp.activate()
            let panel = NSOpenPanel()
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.allowsMultipleSelection = false
            panel.canCreateDirectories = true
            panel.message = String(localized: "Choose the folder where you keep your git repositories", bundle: .module)
            panel.prompt = String(localized: "Choose folder", bundle: .module)
            panel.directoryURL = current ?? FileManager.default.homeDirectoryForCurrentUser
            return panel.runModal() == .OK ? panel.url : nil
        }
    }
}
