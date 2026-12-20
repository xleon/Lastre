import Darwin
import Foundation

/// A single reading of the memory counters.
public struct MemorySnapshot: Sendable, Equatable {
    public let stats: MemoryStats
    public let pressure: MemoryPressure?
}

/// Reads `host_statistics64`, `vm.swapusage` and the pressure level. None of them needs root.
public struct MemoryReader: Sendable {
    public init() {}

    public nonisolated func read() -> MemorySnapshot? {
        guard let counts = Self.readCounts(), let pageSize = Self.pageSize() else { return nil }
        let stats = MemoryStats.make(
            counts: counts,
            pageSize: pageSize,
            physical: ProcessInfo.processInfo.physicalMemory,
            swapUsed: Self.swapUsed()
        )
        return MemorySnapshot(stats: stats, pressure: Self.pressure())
    }

    private static func pageSize() -> UInt64? {
        var size: vm_size_t = 0
        guard host_page_size(mach_host_self(), &size) == KERN_SUCCESS, size > 0 else { return nil }
        return UInt64(size)
    }

    private static func readCounts() -> VMCounts? {
        var info = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        return VMCounts(
            internalPages: UInt64(info.internal_page_count),
            purgeable: UInt64(info.purgeable_count),
            wired: UInt64(info.wire_count),
            compressor: UInt64(info.compressor_page_count),
            external: UInt64(info.external_page_count)
        )
    }

    private static func swapUsed() -> UInt64 {
        var usage = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        guard sysctlbyname("vm.swapusage", &usage, &size, nil, 0) == 0 else { return 0 }
        return usage.xsu_used
    }

    private static func pressure() -> MemoryPressure? {
        var level: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 else { return nil }
        return MemoryPressure(sysctlValue: level)
    }
}
