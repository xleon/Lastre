import ComposableArchitecture
import Foundation

/// Asks the user for a folder. The interface lives here; the AppKit panel is injected by the app,
/// because its texts come from the app's string catalog.
public struct FolderPickerClient: Sendable {
    /// Returns the chosen folder, or `nil` if the user cancelled. `current` is where the panel starts.
    public var choose: @Sendable (_ current: URL?) async -> URL?

    public init(choose: @escaping @Sendable (_ current: URL?) async -> URL?) {
        self.choose = choose
    }
}

extension FolderPickerClient: DependencyKey {
    /// Replaced with the AppKit implementation when the store is created.
    public static let liveValue = FolderPickerClient(choose: { _ in nil })

    public static let testValue = FolderPickerClient(
        choose: unimplemented("FolderPickerClient.choose", placeholder: nil)
    )
}

extension DependencyValues {
    public var folderPicker: FolderPickerClient {
        get { self[FolderPickerClient.self] }
        set { self[FolderPickerClient.self] = newValue }
    }
}
