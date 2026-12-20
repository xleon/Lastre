import Foundation

public struct Fan: Equatable, Sendable {
    public var index: Int
    /// Current speed in rpm.
    public var current: Double
    public var minimum: Double
    public var maximum: Double

    public init(index: Int, current: Double, minimum: Double, maximum: Double) {
        self.index = index
        self.current = current
        self.minimum = minimum
        self.maximum = maximum
    }

    /// Fans below 1 rpm are stopped (they don't spin at low load).
    public var isOff: Bool { current < 1 }
}

/// Fan list from SMC keys: `FNum` is the count and `F{i}Ac`, `F{i}Mn`, `F{i}Mx` the rpm.
public enum FanReader {
    /// Sanity cap on `FNum`.
    static let maxFans = 8

    /// Empty when `FNum` is missing or 0 (a fanless Mac). A fan without a readable current speed is skipped.
    public static func fans(read: (String) -> Double?) -> [Fan] {
        guard let count = read("FNum"), count >= 1 else { return [] }
        return (0..<min(Int(count), maxFans)).compactMap { index in
            guard let current = read("F\(index)Ac") else { return nil }
            return Fan(
                index: index,
                current: current,
                minimum: read("F\(index)Mn") ?? 0,
                maximum: read("F\(index)Mx") ?? 0
            )
        }
    }

    public static func fans(from smc: SMCReader) -> [Fan] {
        fans(read: { smc.read(key: $0) })
    }
}
