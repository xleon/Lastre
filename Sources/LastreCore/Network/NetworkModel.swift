import Foundation
import Observation

/// Download and upload speed, in bytes per second, with the history of both.
@MainActor @Observable
public final class NetworkModel: MetricSource {
    /// `nil` until the first delta is available.
    public private(set) var down: Double?
    public private(set) var up: Double?
    public private(set) var downHistory = History<Double>()
    public private(set) var upHistory = History<Double>()

    @ObservationIgnored private let reader: NetworkReader
    @ObservationIgnored private let clock = ContinuousClock()
    @ObservationIgnored private var baseline: (counters: [InterfaceCounters], at: ContinuousClock.Instant)?

    public init(reader: NetworkReader = NetworkReader()) {
        self.reader = reader
    }

    public func sample() async {
        let reader = reader
        let counters = await Task.detached { reader.read() }.value
        let now = clock.now
        defer { baseline = (counters, now) }
        guard let baseline else { return }
        let elapsed = baseline.at.duration(to: now)
        let seconds = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
        guard let rate = NetworkRate.compute(previous: baseline.counters, current: counters, elapsed: seconds) else {
            down = nil
            up = nil
            return
        }
        down = rate.down
        up = rate.up
        downHistory.append(rate.down)
        upHistory.append(rate.up)
    }
}
