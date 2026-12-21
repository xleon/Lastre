import Foundation

/// Battery health as macOS shows it in System Settings › Battery.
public struct BatteryHealth: Sendable, Equatable {
    public enum Condition: Sendable, Equatable { case normal, serviceRecommended }

    public var cycleCount: Int?
    public var designCycleCount: Int?
    /// Maximum capacity in percent as macOS reports it.
    public var maximumCapacity: Int?
    public var condition: Condition?

    public init(
        cycleCount: Int? = nil,
        designCycleCount: Int? = nil,
        maximumCapacity: Int? = nil,
        condition: Condition? = nil
    ) {
        self.cycleCount = cycleCount
        self.designCycleCount = designCycleCount
        self.maximumCapacity = maximumCapacity
        self.condition = condition
    }

    /// Combines the `AppleSmartBattery` registry properties and `system_profiler SPPowerDataType -json`.
    /// `nil` when neither has anything (a desktop Mac).
    public static func parse(registry: [String: Any]?, systemProfiler: Data?) -> BatteryHealth? {
        var health = BatteryHealth()
        health.cycleCount = positiveInt(registry?["CycleCount"])
        health.designCycleCount = positiveInt(registry?["DesignCycleCount9C"])

        if let info = healthInfo(systemProfiler) {
            if health.cycleCount == nil { health.cycleCount = positiveInt(info["sppower_battery_cycle_count"]) }
            if let capacity = positiveInt(info["sppower_battery_health_maximum_capacity"]), capacity <= 100 {
                health.maximumCapacity = capacity
            }
            health.condition = condition(info["sppower_battery_health"])
        }

        let isEmpty = health.cycleCount == nil && health.designCycleCount == nil
            && health.maximumCapacity == nil && health.condition == nil
        return isEmpty ? nil : health
    }

    private static func healthInfo(_ data: Data?) -> [String: Any]? {
        guard let data,
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let entries = root["SPPowerDataType"] as? [[String: Any]]
        else { return nil }
        return entries.lazy.compactMap { $0["sppower_battery_health_info"] as? [String: Any] }.first
    }

    /// Accepts an `Int`, or a string such as "79%" or " 79 % " (digits only). Values ≤ 0 are `nil`.
    private static func positiveInt(_ value: Any?) -> Int? {
        let number: Int?
        switch value {
        case let int as Int: number = int
        case let string as String: number = Int(string.filter(\.isNumber))
        default: number = nil
        }
        guard let number, number > 0 else { return nil }
        return number
    }

    private static func condition(_ value: Any?) -> Condition? {
        guard let text = (value as? String)?.trimmingCharacters(in: .whitespaces), !text.isEmpty else { return nil }
        switch text.lowercased() {
        case "good", "normal": return .normal
        default: return .serviceRecommended
        }
    }
}
