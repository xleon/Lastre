import Darwin
import Foundation

/// Interface counters together with the monotonic time they were read at.
public struct NetworkSample: Sendable, Equatable {
    public let counters: [InterfaceCounters]
    /// `CLOCK_MONOTONIC_RAW` in nanoseconds. Keeps counting while the Mac sleeps, like `ContinuousClock`.
    public let uptimeNanos: UInt64

    public init(counters: [InterfaceCounters], uptimeNanos: UInt64) {
        self.counters = counters
        self.uptimeNanos = uptimeNanos
    }
}

/// Reads the byte counters of the interfaces that count as Internet traffic.
///
/// `getifaddrs` only provides the list of interfaces: its `if_data` counters are 32-bit and wrap
/// at 4 GB. The exact 64-bit counters come from `sysctl` `IFMIB_IFDATA`, which needs no privileges.
public struct NetworkReader: Sendable {
    public init() {}

    public nonisolated func sample() -> NetworkSample {
        NetworkSample(counters: read(), uptimeNanos: clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW))
    }

    public nonisolated func read() -> [InterfaceCounters] {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return [] }
        defer { freeifaddrs(list) }

        var names: [String] = []
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let entry = cursor {
            defer { cursor = entry.pointee.ifa_next }
            guard let address = entry.pointee.ifa_addr, Int32(address.pointee.sa_family) == AF_LINK else { continue }
            let name = String(cString: entry.pointee.ifa_name)
            guard NetworkFilter.counts(name: name, flags: entry.pointee.ifa_flags), !names.contains(name) else { continue }
            names.append(name)
        }
        return names.compactMap(counters)
    }

    private nonisolated func counters(for name: String) -> InterfaceCounters? {
        let index = if_nametoindex(name)
        guard index != 0 else { return nil }
        var mib: [Int32] = [CTL_NET, PF_LINK, NETLINK_GENERIC, IFMIB_IFDATA, Int32(index), IFDATA_GENERAL]
        var data = ifmibdata()
        var size = MemoryLayout<ifmibdata>.size
        guard sysctl(&mib, UInt32(mib.count), &data, &size, nil, 0) == 0 else { return nil }
        return InterfaceCounters(name: name, rx: data.ifmd_data.ifi_ibytes, tx: data.ifmd_data.ifi_obytes)
    }
}
