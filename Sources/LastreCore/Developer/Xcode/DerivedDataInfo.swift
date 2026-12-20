import Foundation

/// What Xcode writes in the `info.plist` of a DerivedData folder: the project it was built for and, when
/// Xcode records it, the last time the folder was used.
public struct DerivedDataInfo: Equatable, Sendable {
    public var workspace: URL
    public var lastAccessed: Date?

    public init(workspace: URL, lastAccessed: Date?) {
        self.workspace = workspace
        self.lastAccessed = lastAccessed
    }

    /// Reads `WorkspacePath` and `LastAccessedDate`. A corrupt plist, or one without a workspace path,
    /// is `nil`: the script skips those folders too.
    public static func parse(_ data: Data) -> DerivedDataInfo? {
        guard
            let object = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
            let dictionary = object as? [String: Any],
            let path = dictionary["WorkspacePath"] as? String, !path.isEmpty
        else { return nil }
        return DerivedDataInfo(
            workspace: URL(filePath: path), lastAccessed: dictionary["LastAccessedDate"] as? Date)
    }
}
