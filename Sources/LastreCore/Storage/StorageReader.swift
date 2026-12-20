import Foundation

/// Reads the capacity of a volume. `volumeAvailableCapacityForImportantUsage` matches Finder
/// (it counts purgeable space as free) but costs 1 to 9 ms, so callers should not read it every second.
public struct StorageReader: Sendable {
    public init() {}

    public func read(volume: URL = URL(fileURLWithPath: "/")) -> StorageUsage? {
        guard
            let values = try? volume.resourceValues(forKeys: [
                .volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey,
            ]),
            let total = values.volumeTotalCapacity,
            let available = values.volumeAvailableCapacityForImportantUsage
        else { return nil }
        return StorageUsage.compute(total: Int64(total), available: available)
    }
}
