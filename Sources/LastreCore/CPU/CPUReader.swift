import Darwin
import Foundation
import IOKit

/// Reads per-core tick counters (`host_processor_info`), the load average and the core layout. None needs root.
public struct CPUReader: Sendable {
    public init() {}

    public nonisolated func ticks() -> [CPUTicks] {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        let result = host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &cpuCount, &info, &infoCount)
        guard result == KERN_SUCCESS, let info else { return [] }
        defer {
            vm_deallocate(
                mach_task_self_,
                vm_address_t(UInt(bitPattern: info)),
                vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride)
            )
        }
        let stride = Int(CPU_STATE_MAX)
        return (0..<Int(cpuCount)).map { cpu in
            func tick(_ state: Int32) -> UInt32 { UInt32(bitPattern: info[cpu * stride + Int(state)]) }
            return CPUTicks(
                user: tick(CPU_STATE_USER),
                system: tick(CPU_STATE_SYSTEM),
                idle: tick(CPU_STATE_IDLE),
                nice: tick(CPU_STATE_NICE)
            )
        }
    }

    public nonisolated func loadAverage() -> LoadAverage {
        var loads = [Double](repeating: 0, count: 3)
        guard getloadavg(&loads, 3) == 3 else { return LoadAverage(one: 0, five: 0, fifteen: 0) }
        return LoadAverage(one: loads[0], five: loads[1], fifteen: loads[2])
    }

    public nonisolated func sample() -> CPUSample {
        CPUSample(ticks: ticks(), load: loadAverage())
    }

    public nonisolated func topology() -> [CoreKind] {
        let count = Self.sysctlInt("hw.logicalcpu") ?? ProcessInfo.processInfo.processorCount
        let efficiency = Self.sysctlInt("hw.nperflevels").flatMap { $0 > 1 ? Self.sysctlInt("hw.perflevel1.logicalcpu") : nil }
        return CPUTopology.kinds(clusterTypes: Self.clusterTypes(), efficiencyCount: efficiency, count: count)
    }

    private static func sysctlInt(_ name: String) -> Int? {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        return Int(value)
    }

    /// Logical CPU index → `"P"` / `"E"`, from the children of `IODeviceTree:/cpus` (`cluster-type` is CFData).
    private static func clusterTypes() -> [Int: String] {
        let cpus = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/cpus")
        guard cpus != 0 else { return [:] }
        defer { IOObjectRelease(cpus) }
        var iterator: io_iterator_t = 0
        guard IORegistryEntryGetChildIterator(cpus, kIODeviceTreePlane, &iterator) == KERN_SUCCESS else { return [:] }
        defer { IOObjectRelease(iterator) }

        var result: [Int: String] = [:]
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            guard
                let type = IORegistryEntryCreateCFProperty(entry, "cluster-type" as CFString, kCFAllocatorDefault, 0)?
                    .takeRetainedValue() as? Data,
                let kind = CPUTopology.decodeClusterType(type),
                let id = IORegistryEntryCreateCFProperty(entry, "logical-cpu-id" as CFString, kCFAllocatorDefault, 0)?
                    .takeRetainedValue() as? Int
            else { continue }
            result[id] = kind
        }
        return result
    }
}
