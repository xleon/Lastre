import Foundation

/// A group of items the script treats alike (`dead`, `orphan_dd`…).
public struct CleanupCategory: Codable, Sendable, Identifiable, Hashable {
    /// The script's key for the category.
    public var id: String
    /// `DEFAULT` in the script: checked by default and counted as "can be freed safely".
    public var isSafe: Bool
    /// `XCODE_SENSITIVE` in the script: locked while Xcode is open.
    public var xcodeSensitive: Bool
    public var items: [CleanupItem]

    public init(id: String, isSafe: Bool, xcodeSensitive: Bool = false, items: [CleanupItem]) {
        self.id = id
        self.isSafe = isSafe
        self.xcodeSensitive = xcodeSensitive
        self.items = items
    }

    /// Everything that can be deleted now: locked items don't count.
    public var reclaimableBytes: Int64 {
        items.lazy.filter { !$0.isLocked }.reduce(0) { $0 + $1.bytes }
    }

    /// What can be freed without a second thought: the reclaimable bytes of a safe category.
    public var safeBytes: Int64 { isSafe ? reclaimableBytes : 0 }

    /// Items that start checked: unlocked ones in a safe category.
    public var defaultSelection: [CleanupItem.ID] {
        isSafe ? items.filter { !$0.isLocked }.map(\.id) : []
    }

    /// The category with `.xcodeRunning` on its items when Xcode is open and the category is
    /// sensitive to it. An item that already has a lock keeps its own reason.
    public func locking(xcodeRunning: Bool) -> CleanupCategory {
        guard xcodeRunning, xcodeSensitive else { return self }
        var copy = self
        for index in copy.items.indices where copy.items[index].lock == nil {
            copy.items[index].lock = .xcodeRunning
        }
        return copy
    }
}

extension Sequence where Element == CleanupCategory {
    public var reclaimableBytes: Int64 { reduce(0) { $0 + $1.reclaimableBytes } }
    public var safeBytes: Int64 { reduce(0) { $0 + $1.safeBytes } }
}
