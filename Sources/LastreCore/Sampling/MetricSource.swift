/// A model that reads one metric on each sampler tick and keeps its own `History`.
///
/// Expensive reads belong in `nonisolated`, `Sendable` readers that `sample()` awaits,
/// so the main actor is never blocked.
@MainActor
public protocol MetricSource: AnyObject {
    /// Whether the source keeps sampling (every 2 s) while the popover is closed.
    var samplesWhileClosed: Bool { get }
    func sample() async
}

public extension MetricSource {
    var samplesWhileClosed: Bool { false }
}
