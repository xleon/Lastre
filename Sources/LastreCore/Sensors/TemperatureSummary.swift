import Foundation

/// One named temperature sensor.
public struct TemperatureSensor: Equatable, Sendable {
    public var name: String
    public var celsius: Double

    public init(name: String, celsius: Double) {
        self.name = name
        self.celsius = celsius
    }
}

/// Average, maximum and sensor count of a group of sensors.
public struct TemperatureStat: Equatable, Sendable {
    public var average: Double
    public var maximum: Double
    public var count: Int
    /// Average of the performance cores only. `nil` when there is no such split.
    public var performanceAverage: Double?

    public init(average: Double, maximum: Double, count: Int, performanceAverage: Double? = nil) {
        self.average = average
        self.maximum = maximum
        self.count = count
        self.performanceAverage = performanceAverage
    }
}

/// Chip and GPU temperatures out of the raw HID sensor list.
public struct TemperatureSummary: Equatable, Sendable {
    public var chip: TemperatureStat?
    public var gpu: TemperatureStat?

    public init(chip: TemperatureStat? = nil, gpu: TemperatureStat? = nil) {
        self.chip = chip
        self.gpu = gpu
    }

    /// Readings outside this range are disabled or broken sensors (some report -22).
    static let validRange: ClosedRange<Double> = 1...150

    /// - Chip: the `pACC` and `eACC MTR` cores, or the `PMU tdie` sensors when there are none.
    /// - GPU: the `GPU MTR` sensors.
    public static func compute(_ sensors: [TemperatureSensor]) -> TemperatureSummary {
        let valid = sensors.filter { validRange.contains($0.celsius) }
        let performance = valid.filter { $0.name.hasPrefix("pACC MTR") }
        let efficiency = valid.filter { $0.name.hasPrefix("eACC MTR") }

        var chip = performance + efficiency
        if chip.isEmpty { chip = valid.filter { $0.name.hasPrefix("PMU tdie") } }

        let gpu = valid.filter { $0.name.hasPrefix("GPU MTR") }
        return TemperatureSummary(
            chip: stat(chip, performance: performance),
            gpu: stat(gpu, performance: [])
        )
    }

    private static func stat(_ sensors: [TemperatureSensor], performance: [TemperatureSensor]) -> TemperatureStat? {
        guard !sensors.isEmpty else { return nil }
        let values = sensors.map(\.celsius)
        return TemperatureStat(
            average: values.reduce(0, +) / Double(values.count),
            maximum: values.max() ?? 0,
            count: values.count,
            performanceAverage: performance.isEmpty ? nil : performance.map(\.celsius).reduce(0, +) / Double(performance.count)
        )
    }
}
