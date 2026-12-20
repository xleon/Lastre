import Foundation
import IOKit

/// Reads GPU utilization from the IOKit `IOAccelerator` services. No privileges needed.
public struct GPUReader: Sendable {
    public init() {}

    /// Highest device utilization (0...1) across all accelerators that report it,
    /// or `nil` when none does (virtual machine, Intel without the key).
    public nonisolated func read() -> Double? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }

        var best: Double?
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            guard let property = IORegistryEntryCreateCFProperty(
                entry, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0
            )?.takeRetainedValue(),
                let statistics = property as? [String: Any],
                let value = GPUStats.utilization(from: statistics)
            else { continue }
            best = max(best ?? value, value)
        }
        return best
    }
}
