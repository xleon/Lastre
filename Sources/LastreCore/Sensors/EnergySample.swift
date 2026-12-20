import Foundation

/// Cumulative energy counters of the IOReport "Energy Model" group at one instant.
public struct EnergySample: Sendable, Equatable {
    /// Channel name to joules since boot of the counter.
    public let joules: [String: Double]
    /// `CLOCK_MONOTONIC_RAW` in nanoseconds. Keeps counting while the Mac sleeps, like `NetworkSample`.
    public let uptimeNanos: UInt64

    public init(joules: [String: Double], uptimeNanos: UInt64) {
        self.joules = joules
        self.uptimeNanos = uptimeNanos
    }
}
