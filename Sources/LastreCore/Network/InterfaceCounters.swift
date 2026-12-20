/// Cumulative byte counters of one network interface.
public struct InterfaceCounters: Sendable, Equatable {
    public let name: String
    /// Bytes received since the interface came up.
    public let rx: UInt64
    /// Bytes sent since the interface came up.
    public let tx: UInt64

    public init(name: String, rx: UInt64, tx: UInt64) {
        self.name = name
        self.rx = rx
        self.tx = tx
    }
}
