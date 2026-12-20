import Foundation

/// How an item is named. The core has no catalog, so a name is either text that is never
/// translated (a path, a device name) or a catalog key the UI resolves.
public enum CleanupName: Codable, Sendable, Hashable {
    case verbatim(String)
    /// A catalog key, optionally with a count for plural variations ("%lld simulators").
    case localized(key: String, count: Int?)
}

/// One thing that can be deleted.
public struct CleanupItem: Codable, Sendable, Identifiable, Hashable {
    /// Stable across scans, for example `sim.dead.<UDID>`.
    public var id: String
    public var name: CleanupName
    /// Gray text after the name (runtime, path, branch…). The UI joins it with " · ".
    public var detail: [String]
    /// A date the UI shows as "N days ago" (last use, last commit…).
    public var date: Date?
    public var bytes: Int64
    public var lock: LockReason?
    /// Run in order; the item counts as deleted only if all of them succeed.
    public var actions: [CleanupAction]

    public init(
        id: String,
        name: CleanupName,
        detail: [String] = [],
        date: Date? = nil,
        bytes: Int64,
        lock: LockReason? = nil,
        actions: [CleanupAction]
    ) {
        self.id = id
        self.name = name
        self.detail = detail
        self.date = date
        self.bytes = bytes
        self.lock = lock
        self.actions = actions
    }

    public var isLocked: Bool { lock != nil }
}
