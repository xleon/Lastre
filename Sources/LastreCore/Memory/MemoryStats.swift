/// Memory figures in bytes, computed like Activity Monitor does.
public struct MemoryStats: Sendable, Equatable {
    /// `internal − purgeable` pages.
    public let app: UInt64
    public let wired: UInt64
    /// Physical memory the compressor occupies.
    public let compressed: UInt64
    /// `app + wired + compressed`.
    public let used: UInt64
    /// File cache: `external + purgeable` pages.
    public let cached: UInt64
    public let swapUsed: UInt64
    public let total: UInt64

    public init(app: UInt64, wired: UInt64, compressed: UInt64, cached: UInt64, swapUsed: UInt64, total: UInt64) {
        self.app = app
        self.wired = wired
        self.compressed = compressed
        self.used = app + wired + compressed
        self.cached = cached
        self.swapUsed = swapUsed
        self.total = total
    }

    /// Pure conversion from page counters; subtractions saturate at 0.
    public static func make(counts: VMCounts, pageSize: UInt64, physical: UInt64, swapUsed: UInt64) -> MemoryStats {
        let appPages = counts.internalPages > counts.purgeable ? counts.internalPages - counts.purgeable : 0
        return MemoryStats(
            app: appPages * pageSize,
            wired: counts.wired * pageSize,
            compressed: counts.compressor * pageSize,
            cached: (counts.external + counts.purgeable) * pageSize,
            swapUsed: swapUsed,
            total: physical
        )
    }

    /// Used memory as a 0–100 percentage of the installed memory.
    public var usedPercent: Double {
        guard total > 0 else { return 0 }
        return min(100, Double(used) / Double(total) * 100)
    }
}
