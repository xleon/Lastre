import Foundation

/// A source of cleanable items: simulators, DerivedData, worktrees. It scans and returns them grouped
/// by category, and says again, right before a deletion, whether an item is still safe to delete.
public protocol CleanupScanner: Sendable {
    /// Stable id of the section (`simulators`, `derivedData`, `worktrees`).
    var id: String { get }

    /// Reads the disk. Runs in the background, cancellable, and throws `CleanupScanError` when a
    /// tool it needs is missing.
    func scan() async throws -> [CleanupCategory]

    /// What a snapshot of this scanner depends on besides time (the repositories folder, for worktrees).
    /// A snapshot saved under another key is ignored.
    var cacheKey: String? { get }

    /// Reads the current state of the items and returns the locks that apply now (a simulator that
    /// booted since the scan, a worktree that got changes). Items missing from the result are free.
    func revalidate(_ items: [CleanupItem]) async -> [CleanupItem.ID: LockReason]

    /// Called after an item was deleted successfully, so a scanner can drop its own state.
    func didDelete(_ itemID: CleanupItem.ID) async
}

extension CleanupScanner {
    public var cacheKey: String? { nil }

    public func didDelete(_ itemID: CleanupItem.ID) async {}
}

public enum CleanupScanError: Error, Equatable, Sendable {
    /// `xcrun`, `git`… isn't available.
    case toolMissing(String)
    case failed(String)
}
