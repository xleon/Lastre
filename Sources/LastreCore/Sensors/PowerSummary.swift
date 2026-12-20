import Foundation

public enum PowerKind: String, Sendable, Equatable, CaseIterable {
    case cpu, gpu, memory, neuralEngine
}

public struct PowerComponent: Sendable, Equatable {
    public let kind: PowerKind
    public let watts: Double

    public init(kind: PowerKind, watts: Double) {
        self.kind = kind
        self.watts = watts
    }
}

public enum PowerSummary {
    /// The IOReport channel names that feed each component. `ECPU`/`PCPU` are left out on purpose: `CPU Energy`
    /// already includes them, so summing both would count the CPU twice.
    static func kind(of channel: String) -> PowerKind? {
        if channel == "CPU Energy" { return .cpu }
        if channel == "GPU Energy" { return .gpu }
        if channel.hasPrefix("ANE") { return .neuralEngine }
        if channel.hasPrefix("DRAM") { return .memory }
        return nil
    }

    /// Watts per component between two samples. `nil` when the interval is not positive or longer than `maxGap`
    /// (the caller then takes `current` as the new baseline).
    ///
    /// A channel is "alive" once its counter has changed; a component shows up as soon as one of its channels is
    /// alive, even if it reads 0 W right now. A negative delta (counter reset) counts as 0 for that round.
    public static func compute(
        previous: EnergySample, current: EnergySample, alive: Set<String>, maxGap: Double = 5
    ) -> (components: [PowerComponent], alive: Set<String>)? {
        let seconds = Double(current.uptimeNanos &- previous.uptimeNanos) / 1e9
        guard current.uptimeNanos > previous.uptimeNanos, seconds <= maxGap else { return nil }
        var alive = alive
        var joules: [PowerKind: Double] = [:]
        for (channel, now) in current.joules {
            guard let kind = kind(of: channel), let before = previous.joules[channel] else { continue }
            let delta = now - before
            if delta != 0 { alive.insert(channel) }
            joules[kind, default: 0] += max(delta, 0)
        }
        let components = PowerKind.allCases.compactMap { kind -> PowerComponent? in
            let shown = alive.contains { Self.kind(of: $0) == kind }
            return shown ? PowerComponent(kind: kind, watts: (joules[kind] ?? 0) / seconds) : nil
        }
        return (components, alive)
    }

    /// Joules for an IOReport unit label; `nil` for any other unit.
    public static func joules(_ value: Double, unit: String) -> Double? {
        switch unit {
        case "mJ": value / 1e3
        case "uJ", "µJ": value / 1e6
        case "nJ": value / 1e9
        default: nil
        }
    }
}
