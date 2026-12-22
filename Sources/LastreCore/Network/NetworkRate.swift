import Foundation

public enum NetworkRate {
    /// Longest gap between two readings that still produces a rate. A longer one (the popover was
    /// closed) makes the new reading the baseline instead.
    public static let maxElapsed: TimeInterval = 5

    /// Whether the system counts what is received. On some Macs the Wi-Fi interface's received counter stays
    /// at 0, or at the few bytes of its first moments, while the sent one grows. Even a pure upload receives
    /// its acknowledgements, so less than 1/500 of the bytes sent means the counter is stuck.
    static func countsReceived(_ counters: [InterfaceCounters]) -> Bool {
        let rx = counters.reduce(UInt64(0)) { $0 &+ $1.rx }
        let tx = counters.reduce(UInt64(0)) { $0 &+ $1.tx }
        return tx < 1_000_000 || rx >= tx / 500
    }

    /// Bytes per second received and sent between two readings. Only interfaces present in both
    /// count. An interface whose counter went down (reset or reappearance) contributes 0.
    /// `down` is `nil` when the system doesn't count what is received (see `countsReceived`).
    /// Returns `nil` when `elapsed` is not in `(0, maxElapsed]`.
    public static func compute(
        previous: [InterfaceCounters],
        current: [InterfaceCounters],
        elapsed: TimeInterval
    ) -> (down: Double?, up: Double)? {
        guard elapsed > 0, elapsed <= maxElapsed else { return nil }
        let before = Dictionary(previous.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        var rx: UInt64 = 0
        var tx: UInt64 = 0
        for now in current {
            guard let old = before[now.name] else { continue }
            if now.rx >= old.rx { rx &+= now.rx - old.rx }
            if now.tx >= old.tx { tx &+= now.tx - old.tx }
        }
        return (countsReceived(current) ? Double(rx) / elapsed : nil, Double(tx) / elapsed)
    }
}
