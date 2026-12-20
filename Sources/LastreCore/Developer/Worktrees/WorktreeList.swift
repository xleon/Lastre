import Foundation

/// One entry of `git worktree list --porcelain -z`.
public struct ListedWorktree: Equatable, Sendable {
    public var path: URL
    public var head: String
    /// The branch name without `refs/heads/`; `nil` when detached.
    public var branch: String?
    public var isDetached: Bool
    public var isLocked: Bool
    /// The reason given to `git worktree lock --reason`, if any.
    public var lockReason: String?
    public var isPrunable: Bool

    public init(
        path: URL, head: String = "", branch: String? = nil, isDetached: Bool = false,
        isLocked: Bool = false, lockReason: String? = nil, isPrunable: Bool = false
    ) {
        self.path = path
        self.head = head
        self.branch = branch
        self.isDetached = isDetached
        self.isLocked = isLocked
        self.lockReason = lockReason
        self.isPrunable = isPrunable
    }
}

public enum WorktreeList {
    /// Parses `git worktree list --porcelain -z`: attributes end in NUL and a record ends with an empty
    /// one, so paths with spaces, newlines or non-ASCII characters survive. The first record is the
    /// repository's main worktree and is skipped, as are `bare` ones.
    public static func parse(_ data: Data) -> [ListedWorktree] {
        var records: [[String]] = []
        var current: [String] = []
        for field in data.split(separator: 0, omittingEmptySubsequences: false) {
            if field.isEmpty {
                if !current.isEmpty { records.append(current) }
                current = []
            } else {
                current.append(String(decoding: field, as: UTF8.self))
            }
        }
        if !current.isEmpty { records.append(current) }

        return records.dropFirst().compactMap { fields in
            var worktree: ListedWorktree?
            var isBare = false
            for field in fields {
                let (key, value) = split(field)
                switch key {
                case "worktree": worktree = ListedWorktree(path: URL(filePath: value ?? "", directoryHint: .isDirectory))
                case "HEAD": worktree?.head = value ?? ""
                case "branch": worktree?.branch = value.map { $0.hasPrefix("refs/heads/") ? String($0.dropFirst(11)) : $0 }
                case "detached": worktree?.isDetached = true
                case "locked":
                    worktree?.isLocked = true
                    worktree?.lockReason = value
                case "prunable": worktree?.isPrunable = true
                case "bare": isBare = true
                default: break
                }
            }
            return isBare ? nil : worktree
        }
    }

    private static func split(_ field: String) -> (String, String?) {
        guard let space = field.firstIndex(of: " ") else { return (field, nil) }
        return (String(field[..<space]), String(field[field.index(after: space)...]))
    }
}
