/// Used and total space of a volume, derived from the total and the space available for important usage.
public struct StorageUsage: Sendable, Equatable {
    public let total: Int64
    public let available: Int64
    public let used: Int64

    /// Used share of the volume, 0...1.
    public var fraction: Double { Double(used) / Double(total) }

    /// Returns `nil` when `total` is not positive. `available` above `total` is clamped so `used` is never negative.
    public static func compute(total: Int64, available: Int64) -> StorageUsage? {
        guard total > 0 else { return nil }
        let free = min(max(available, 0), total)
        return StorageUsage(total: total, available: free, used: total - free)
    }
}
