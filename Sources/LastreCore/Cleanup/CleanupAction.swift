import Foundation

/// A deletion described as data, so it can be stored in the cache, checked against the allowlist
/// (`PathGuard`) and revalidated right before it runs. Never a closure.
public enum CleanupAction: Codable, Sendable, Hashable {
    /// Removes everything inside the directory but keeps the directory (the script's `empty_dir`).
    case emptyDirectory(URL)
    /// Removes the directory itself (`rm -rf`). Never to the Trash: it wouldn't free the space.
    case removeDirectory(URL)
    /// `/usr/bin/xcrun simctl <arguments>`.
    case simctl([String])
    /// `/usr/bin/git -C <repo> worktree remove <path>`. Never with `--force`.
    case gitWorktreeRemove(repo: URL, path: URL)
    /// Removes a build folder git ignores, after asking git again that it is still ignored and holds
    /// nothing tracked.
    case removeBuildFolder(repo: URL, path: URL)
    /// A package manager's own cache cleaning command, one of a closed list.
    case toolCommand(ToolCommand)
}
