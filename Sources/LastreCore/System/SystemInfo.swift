import Darwin
import Foundation

/// Static facts about this Mac: chip, installed memory and boot time.
public struct SystemInfo: Sendable, Equatable {
    public let chipName: String
    public let physicalMemory: UInt64
    public let bootDate: Date

    public init(chipName: String, physicalMemory: UInt64, bootDate: Date) {
        self.chipName = chipName
        self.physicalMemory = physicalMemory
        self.bootDate = bootDate
    }

    public static func current() -> SystemInfo {
        SystemInfo(
            chipName: sysctlString("machdep.cpu.brand_string") ?? "Mac",
            physicalMemory: ProcessInfo.processInfo.physicalMemory,
            bootDate: sysctlBootTime().map(bootDate(from:)) ?? Date()
        )
    }

    public static func bootDate(from time: timeval) -> Date {
        Date(timeIntervalSince1970: TimeInterval(time.tv_sec) + TimeInterval(time.tv_usec) / 1_000_000)
    }

    private static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 1 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        let bytes = buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
        let value = String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .whitespaces)
        return value.isEmpty ? nil : value
    }

    private static func sysctlBootTime() -> timeval? {
        var time = timeval()
        var size = MemoryLayout<timeval>.size
        guard sysctlbyname("kern.boottime", &time, &size, nil, 0) == 0 else { return nil }
        return time
    }
}
