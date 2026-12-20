import ComposableArchitecture
import LastreCore

/// IOReport "Energy Model" counters. `nil` when the subscription isn't available on this Mac.
@DependencyClient
public struct EnergyClient: Sendable {
    public var sample: @Sendable () async -> EnergySample?
}

/// Holds the IOReport subscription, created on first use. If it fails, it is not retried.
private actor EnergyHardware {
    private var reader: IOReportEnergyReader?
    private var failed = false

    func sample() -> EnergySample? {
        if reader == nil, !failed {
            reader = IOReportEnergyReader()
            failed = reader == nil
        }
        return reader?.sample()
    }
}

extension EnergyClient: DependencyKey {
    public static let liveValue: EnergyClient = {
        let hardware = EnergyHardware()
        return EnergyClient(sample: { await hardware.sample() })
    }()
}

extension DependencyValues {
    public var energy: EnergyClient {
        get { self[EnergyClient.self] }
        set { self[EnergyClient.self] = newValue }
    }
}
