import Observation

@MainActor @Observable
public final class MemoryModel: MetricSource {
    public private(set) var stats: MemoryStats?
    public private(set) var pressure: MemoryPressure?
    /// Used memory as a 0–100 percentage.
    public private(set) var history = History<Double>()

    @ObservationIgnored private let reader = MemoryReader()

    public init() {}

    public func sample() async {
        let reader = reader
        let snapshot = await Task.detached { reader.read() }.value
        guard let snapshot else { return }
        stats = snapshot.stats
        pressure = snapshot.pressure
        history.append(snapshot.stats.usedPercent)
    }
}
