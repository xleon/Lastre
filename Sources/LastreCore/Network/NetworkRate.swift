import Foundation

public enum NetworkRate {
    /// Longest gap between two readings that still produces a rate. A longer one (the popover was
    /// closed) makes the new reading the baseline instead.
    public static let maxElapsed: TimeInterval = 5

    /// Bytes per second received and sent between two readings. Only interfaces present in both
    /// count. An interface whose counter went down (reset or reappearance) contributes 0.
    /// Returns `nil` when `elapsed` is not in `(0, maxElapsed]`.
    public static func compute(
        previous: [InterfaceCounters],
        current: [InterfaceCounters],
        elapsed: TimeInterval
    ) -> (down: Double, up: Double)? {
        guard elapsed > 0, elapsed <= maxElapsed else { return nil }
        let before = Dictionary(previous.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        var rx: UInt64 = 0
        var tx: UInt64 = 0
        for now in current {
            guard let old = before[now.name] else { continue }
            if now.rx >= old.rx { rx &+= now.rx - old.rx }
            if now.tx >= old.tx { tx &+= now.tx - old.tx }
        }
        return (Double(rx) / elapsed, Double(tx) / elapsed)
    }
}
