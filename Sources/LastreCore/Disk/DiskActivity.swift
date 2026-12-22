import Darwin
import Foundation
import IOKit

/// Bytes read and written by each physical disk since it was attached, with the monotonic time of the reading.
public struct DiskSample: Sendable, Equatable {
    public struct Counters: Sendable, Equatable {
        public let read: UInt64
        public let written: UInt64

        public init(read: UInt64, written: UInt64) {
            self.read = read
            self.written = written
        }
    }

    /// Keyed by the driver's registry id, unique until the Mac restarts.
    public let disks: [UInt64: Counters]
    public let uptimeNanos: UInt64

    public init(disks: [UInt64: Counters], uptimeNanos: UInt64) {
        self.disks = disks
        self.uptimeNanos = uptimeNanos
    }
}

/// Bytes per second read and written, all physical disks together.
public struct DiskRate: Sendable, Equatable {
    public let read: Double
    public let written: Double
    public var total: Double { read + written }

    /// Longest gap between two readings that still gives a rate: a longer one spans a closed popover.
    static let maxElapsed: TimeInterval = 12

    public init(read: Double, written: Double) {
        self.read = read
        self.written = written
    }

    /// Only disks in both readings count: a disk that was just attached brings its whole history.
    public static func compute(previous: DiskSample, current: DiskSample) -> DiskRate? {
        guard current.uptimeNanos > previous.uptimeNanos else { return nil }
        let elapsed = Double(current.uptimeNanos - previous.uptimeNanos) / 1e9
        guard elapsed <= maxElapsed else { return nil }
        var read: UInt64 = 0
        var written: UInt64 = 0
        for (id, now) in current.disks {
            guard let before = previous.disks[id] else { continue }
            if now.read > before.read { read &+= now.read - before.read }
            if now.written > before.written { written &+= now.written - before.written }
        }
        return DiskRate(read: Double(read) / elapsed, written: Double(written) / elapsed)
    }
}

/// Reads the byte counters of the IOKit `IOBlockStorageDriver` services. No privileges needed.
///
/// Its `Total Time` counters are left out on purpose: they add up simultaneous operations (300% was seen
/// while writing a file), so they don't tell how busy the disk is.
public struct DiskReader: Sendable {
    public init() {}

    public nonisolated func sample() -> DiskSample {
        DiskSample(disks: read(), uptimeNanos: clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW))
    }

    private nonisolated func read() -> [UInt64: DiskSample.Counters] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(
            kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &iterator) == KERN_SUCCESS else { return [:] }
        defer { IOObjectRelease(iterator) }

        var disks: [UInt64: DiskSample.Counters] = [:]
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            var id: UInt64 = 0
            guard !isDiskImage(entry), IORegistryEntryGetRegistryEntryID(entry, &id) == KERN_SUCCESS,
                let property = IORegistryEntryCreateCFProperty(entry, "Statistics" as CFString, kCFAllocatorDefault, 0),
                let counters = Self.counters(from: property.takeRetainedValue() as? [String: Any] ?? [:])
            else { continue }
            disks[id] = counters
        }
        return disks
    }

    static func counters(from statistics: [String: Any]) -> DiskSample.Counters? {
        guard let read = statistics["Bytes (Read)"] as? NSNumber,
            let written = statistics["Bytes (Write)"] as? NSNumber else { return nil }
        return DiskSample.Counters(read: read.uint64Value, written: written.uint64Value)
    }

    /// What a mounted disk image reads and writes is already counted by the disk its file is on.
    private nonisolated func isDiskImage(_ entry: io_registry_entry_t) -> Bool {
        let protocolInfo = IORegistryEntrySearchCFProperty(
            entry, kIOServicePlane, "Protocol Characteristics" as CFString, kCFAllocatorDefault,
            IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)) as? [String: Any]
        return protocolInfo?["Physical Interconnect"] as? String == "Virtual Interface"
    }
}
