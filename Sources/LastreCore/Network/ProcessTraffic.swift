import Darwin
import Foundation

/// Bytes each process has received over Wi-Fi and Ethernet, with the monotonic time of the reading.
public struct ProcessTraffic: Sendable, Equatable {
    /// Keyed by `name.pid`.
    public let received: [String: UInt64]
    public let uptimeNanos: UInt64

    public init(received: [String: UInt64], uptimeNanos: UInt64) {
        self.received = received
        self.uptimeNanos = uptimeNanos
    }

    /// Longest gap between two readings that still gives a rate: a longer one spans a closed popover.
    static let maxElapsed: TimeInterval = 12

    /// Bytes per second received between two readings, or `nil` if they are too far apart. A process that
    /// ended, or closed connections, counts less than before: it contributes 0. A new one contributes all it has.
    public static func rate(previous: ProcessTraffic, current: ProcessTraffic) -> Double? {
        guard current.uptimeNanos > previous.uptimeNanos else { return nil }
        let elapsed = Double(current.uptimeNanos - previous.uptimeNanos) / 1e9
        guard elapsed <= maxElapsed else { return nil }
        let bytes = current.received.reduce(UInt64(0)) { total, entry in
            let before = previous.received[entry.key] ?? 0
            return entry.value > before ? total &+ (entry.value - before) : total
        }
        return Double(bytes) / elapsed
    }

    /// Parses `nettop -P -L 1 -n -x -J bytes_in`: a header (`,bytes_in,`) and one `name.pid,bytes,` line per
    /// process. The name may hold commas, so the number is taken from the end. `nil` without that header.
    static func parse(_ output: String) -> [String: UInt64]? {
        let lines = output.split(whereSeparator: \.isNewline)
        guard lines.first == ",bytes_in," else { return nil }
        var received: [String: UInt64] = [:]
        for line in lines.dropFirst() {
            let fields = line.split(separator: ",", omittingEmptySubsequences: false)
            guard fields.count >= 3, let bytes = UInt64(fields[fields.count - 2]) else { continue }
            received[fields.dropLast(2).joined(separator: ","), default: 0] += bytes
        }
        return received
    }
}

/// Reads the traffic of each process with `nettop`, for the Macs whose interface counters miss what is
/// received (see `NetworkRate.countsReceived`). It launches a process, so it is only used on those.
public struct ProcessTrafficReader: Sendable {
    private static let executable = URL(filePath: "/usr/bin/nettop")
    /// `-n` matters: without it `nettop` waits for the DNS name of every connection, and can hang.
    private static let arguments = ["-P", "-L", "1", "-n", "-x", "-t", "wifi", "-t", "wired", "-J", "bytes_in"]
    /// It usually takes well under 1 s.
    private static let timeout: Duration = .seconds(10)
    private let runner: any CommandRunning

    public init(runner: any CommandRunning = ProcessRunner()) {
        self.runner = runner
    }

    public func read() async -> ProcessTraffic? {
        guard let result = try? await runner.run(Self.executable, Self.arguments, timeout: Self.timeout),
            result.status == 0, let received = ProcessTraffic.parse(result.stdout) else { return nil }
        return ProcessTraffic(received: received, uptimeNanos: clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW))
    }
}
