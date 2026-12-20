/// CPU utilization between two readings, as 0...1 fractions.
public struct CPUUsage: Sendable, Equatable {
    /// Busy share of all cores (user + system).
    public let total: Double
    /// User share, nice included.
    public let user: Double
    public let system: Double
    /// Busy share of each logical CPU, in index order.
    public let perCore: [Double]

    public init(total: Double, user: Double, system: Double, perCore: [Double]) {
        self.total = total
        self.user = user
        self.system = system
        self.perCore = perCore
    }

    /// Usage over the interval between two readings. `nil` if the core count changed.
    public static func compute(previous: [CPUTicks], current: [CPUTicks]) -> CPUUsage? {
        guard previous.count == current.count, !current.isEmpty else { return nil }
        var user = 0.0, system = 0.0, all = 0.0
        var perCore: [Double] = []
        perCore.reserveCapacity(current.count)
        for (before, after) in zip(previous, current) {
            // The counters wrap around, so the difference is taken modulo 2^32.
            let u = Double(after.user &- before.user) + Double(after.nice &- before.nice)
            let s = Double(after.system &- before.system)
            let i = Double(after.idle &- before.idle)
            let sum = u + s + i
            user += u
            system += s
            all += sum
            perCore.append(sum > 0 ? (u + s) / sum : 0)
        }
        guard all > 0 else {
            return CPUUsage(total: 0, user: 0, system: 0, perCore: perCore)
        }
        return CPUUsage(total: (user + system) / all, user: user / all, system: system / all, perCore: perCore)
    }
}
