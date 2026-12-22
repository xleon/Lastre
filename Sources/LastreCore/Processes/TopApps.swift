import Darwin
import Foundation

/// What one app (a process and the helpers it is responsible for) uses.
public struct AppUsage: Equatable, Sendable, Identifiable {
    /// The responsible pid.
    public var id: pid_t
    /// Fraction of the whole CPU (every core), like the CPU section: 1 means all cores are busy.
    public var cpu: Double
    /// Sum of the physical footprints, in bytes.
    public var memory: UInt64

    public init(id: pid_t, cpu: Double, memory: UInt64) {
        self.id = id
        self.cpu = cpu
        self.memory = memory
    }
}

public enum TopApps {
    public enum Metric: Sendable { case cpu, memory }

    /// Usage per app between two snapshots.
    ///
    /// CPU only counts processes present in both snapshots with the same start time (a reused
    /// pid is a different process) and drops negative deltas. Memory takes every process in `current`.
    /// A process whose responsible isn't in `current` is its own app.
    public static func compute(
        previous: ProcessSnapshot,
        current: ProcessSnapshot,
        timebase: Timebase,
        coreCount: Int
    ) -> [AppUsage] {
        let elapsed = current.time > previous.time ? Double(current.time - previous.time) : 0
        let available = elapsed * Double(max(coreCount, 1))
        var cpu: [pid_t: Double] = [:]
        var memory: [pid_t: UInt64] = [:]

        for (pid, sample) in current.samples {
            let group = current.samples[sample.responsible] != nil ? sample.responsible : pid
            memory[group, default: 0] &+= sample.footprint
            var fraction = 0.0
            if available > 0,
               let before = previous.samples[pid],
               before.startTime == sample.startTime,
               sample.cpuTicks >= before.cpuTicks {
                fraction = timebase.nanoseconds(sample.cpuTicks - before.cpuTicks) / available
            }
            cpu[group, default: 0] += fraction
        }
        return memory.map { AppUsage(id: $0.key, cpu: cpu[$0.key] ?? 0, memory: $0.value) }
    }

    /// The `count` largest by `metric`; ties break by `name` and then by pid.
    public static func top(
        _ usages: [AppUsage],
        by metric: Metric,
        count: Int = 5,
        name: (pid_t) -> String
    ) -> [AppUsage] {
        func value(_ usage: AppUsage) -> Double {
            switch metric {
            case .cpu: usage.cpu
            case .memory: Double(usage.memory)
            }
        }
        let sorted = usages.sorted { lhs, rhs in
            let (a, b) = (value(lhs), value(rhs))
            if a != b { return a > b }
            let order = name(lhs.id).localizedCaseInsensitiveCompare(name(rhs.id))
            if order != .orderedSame { return order == .orderedAscending }
            return lhs.id < rhs.id
        }
        return Array(sorted.prefix(count))
    }
}
