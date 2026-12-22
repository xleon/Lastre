/// Why an item can't be deleted right now. Closed on purpose: the UI maps each case to a catalog
/// string, so a section never has to touch the enum or ship text from the core.
public enum LockReason: Codable, Sendable, Hashable {
    /// A booted simulator.
    case booted
    /// Xcode is open and the category is one the script marks as XCODE_SENSITIVE.
    case xcodeRunning
    /// A worktree with uncommitted changes.
    case uncommittedChanges
    /// A worktree git has locked (`git worktree lock`), with git's reason if any.
    case gitLocked(String?)
    /// Something is using the item (for example a live agent working in the worktree).
    case inUse
    /// A worktree with commits that exist nowhere else.
    case unreachableCommits
    /// A worktree can only be removed from inside the repositories folder of Settings, and it is
    /// unset, missing or unusable.
    case reposFolderUnavailable
    /// The Android emulator of this AVD is running, or that can't be ruled out.
    case emulatorRunning
}
