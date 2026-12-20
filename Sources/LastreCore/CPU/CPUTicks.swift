/// Cumulative scheduler ticks of one logical CPU, as `host_processor_info` reports them.
/// The counters are 32-bit and wrap around.
public struct CPUTicks: Sendable, Equatable {
    public var user: UInt32
    public var system: UInt32
    public var idle: UInt32
    public var nice: UInt32

    public init(user: UInt32, system: UInt32, idle: UInt32, nice: UInt32) {
        self.user = user
        self.system = system
        self.idle = idle
        self.nice = nice
    }
}

/// The kind of a logical CPU on Apple Silicon.
public enum CoreKind: Sendable, Equatable {
    case performance, efficiency, unknown
}

/// Load averages over 1, 5 and 15 minutes.
public struct LoadAverage: Sendable, Equatable {
    public var one: Double
    public var five: Double
    public var fifteen: Double

    public init(one: Double, five: Double, fifteen: Double) {
        self.one = one
        self.five = five
        self.fifteen = fifteen
    }
}

/// One reading: the tick counters of every logical CPU plus the load average.
public struct CPUSample: Sendable, Equatable {
    public var ticks: [CPUTicks]
    public var load: LoadAverage

    public init(ticks: [CPUTicks], load: LoadAverage) {
        self.ticks = ticks
        self.load = load
    }
}
