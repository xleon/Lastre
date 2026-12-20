import Foundation

/// Why a folder can't be used as the repositories folder.
public enum ReposFolderIssue: Equatable, Sendable {
    /// The folder doesn't exist.
    case missing
    /// The path exists but is not a directory.
    case notDirectory
    /// `/`, the home folder or anything under `~/Library`: walking it would hit protected folders.
    case tooBroad
}

public enum ReposFolderValidator {
    /// Returns the problem with `url`, or `nil` when it can be used. Symlinks are resolved before comparing.
    public static func validate(
        _ url: URL,
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        fileManager: FileManager = .default
    ) -> ReposFolderIssue? {
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory) else { return .missing }
        guard isDirectory.boolValue else { return .notDirectory }

        let path = url.resolvingSymlinksInPath().standardizedFileURL.path
        let homePath = home.resolvingSymlinksInPath().standardizedFileURL.path
        let library = homePath + "/Library"
        if path == "/" || path == homePath || path == library || path.hasPrefix(library + "/") {
            return .tooBroad
        }
        return nil
    }
}
