import Foundation

public enum GPUStats {
    public static let utilizationKey = "Device Utilization %"

    /// Device utilization as a 0...1 fraction from an accelerator's `PerformanceStatistics`.
    /// Returns `nil` when the key is missing or isn't a number; values above 100 are clamped.
    public static func utilization(from statistics: [String: Any]) -> Double? {
        guard let number = statistics[utilizationKey] as? NSNumber else { return nil }
        let percent = number.doubleValue
        guard percent.isFinite else { return nil }
        return min(max(percent, 0), 100) / 100
    }
}
