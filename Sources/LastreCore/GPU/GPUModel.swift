import Observation

@MainActor @Observable
public final class GPUModel: MetricSource {
    /// Latest utilization as a 0...1 fraction. Keeps the last value if a single reading fails.
    public private(set) var utilization: Double?
    /// Utilization history in percent (0...100), oldest first.
    public private(set) var history = History<Double>()
    /// `false` once the first reading found no GPU statistics: the section is then hidden.
    public private(set) var isAvailable = true

    @ObservationIgnored private let reader: GPUReader
    @ObservationIgnored private var hasSampled = false

    public init(reader: GPUReader = GPUReader()) {
        self.reader = reader
    }

    public func sample() async {
        let reader = reader
        let value = await Task.detached { reader.read() }.value
        if !hasSampled {
            hasSampled = true
            isAvailable = value != nil
        }
        guard let value else { return }
        utilization = value
        history.append(value * 100)
    }
}
