import Observation

/// Battery state, read on every tick (the read is cheap). `status` is `nil` without an internal battery.
@MainActor @Observable
public final class BatteryModel: MetricSource {
    public private(set) var status: BatteryStatus?

    @ObservationIgnored private let reader: BatteryReader

    public init(reader: BatteryReader = BatteryReader()) {
        self.reader = reader
    }

    public func sample() async {
        status = reader.read()
    }
}
