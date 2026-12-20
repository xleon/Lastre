/// The page counters of `vm_statistics64` that the memory figures are built from.
public struct VMCounts: Sendable, Equatable {
    public var internalPages: UInt64
    public var purgeable: UInt64
    public var wired: UInt64
    public var compressor: UInt64
    public var external: UInt64

    public init(internalPages: UInt64, purgeable: UInt64, wired: UInt64, compressor: UInt64, external: UInt64) {
        self.internalPages = internalPages
        self.purgeable = purgeable
        self.wired = wired
        self.compressor = compressor
        self.external = external
    }
}
