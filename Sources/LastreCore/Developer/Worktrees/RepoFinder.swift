import Foundation

/// Finds the git repositories one or two levels below the repositories folder.
public enum RepoFinder {
    /// Folders that are never searched or entered: they hold other tools' checkouts or build output.
    static let skipped: Set<String> = ["node_modules", ".build", ".claude"]

    /// Directories with a `.git` **directory** (a linked worktree has a `.git` file, so it isn't a
    /// repository here) at depth 1 or 2 below `root`, sorted by path. It doesn't descend into a
    /// repository and it doesn't follow symlinks.
    public static func find(root: URL, fileManager: FileManager = .default) -> [URL] {
        var repositories: [URL] = []
        for child in subdirectories(of: root, fileManager) {
            if isRepository(child, fileManager) {
                repositories.append(child)
                continue
            }
            for grandchild in subdirectories(of: child, fileManager) where isRepository(grandchild, fileManager) {
                repositories.append(grandchild)
            }
        }
        return repositories.sorted { $0.path < $1.path }
    }

    private static func subdirectories(of url: URL, _ fileManager: FileManager) -> [URL] {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey]
        let children = (try? fileManager.contentsOfDirectory(at: url, includingPropertiesForKeys: keys)) ?? []
        return children.filter { child in
            guard !skipped.contains(child.lastPathComponent) else { return false }
            let values = try? child.resourceValues(forKeys: Set(keys))
            return values?.isDirectory == true && values?.isSymbolicLink != true
        }
    }

    private static func isRepository(_ url: URL, _ fileManager: FileManager) -> Bool {
        var isDirectory: ObjCBool = false
        let git = url.appending(path: ".git").path
        return fileManager.fileExists(atPath: git, isDirectory: &isDirectory) && isDirectory.boolValue
    }
}
