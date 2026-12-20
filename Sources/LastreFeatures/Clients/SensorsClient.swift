import ComposableArchitecture
import LastreCore

/// Temperatures (HID) and fans (SMC). Both are empty when the machine, or this macOS, doesn't expose them.
@DependencyClient
public struct SensorsClient: Sendable {
    public var temperatures: @Sendable () async -> [TemperatureSensor] = { [] }
    public var fans: @Sendable () async -> [Fan] = { [] }
}

/// Owns the HID client and the SMC connection, opened once on first use. Being an actor serializes the
/// reads, so the non-`Sendable` readers never run concurrently. Per-component power (#26) reads
/// through the same `SMCReader`.
private actor SensorsHardware {
    private lazy var hid = HIDTemperatureReader()
    private lazy var smc = SMCReader()

    func temperatures() -> [TemperatureSensor] {
        hid?.read() ?? []
    }

    func fans() -> [Fan] {
        smc.map(FanReader.fans(from:)) ?? []
    }
}

extension SensorsClient: DependencyKey {
    public static let liveValue: SensorsClient = {
        let hardware = SensorsHardware()
        return SensorsClient(
            temperatures: { await hardware.temperatures() },
            fans: { await hardware.fans() }
        )
    }()
}

extension DependencyValues {
    public var sensors: SensorsClient {
        get { self[SensorsClient.self] }
        set { self[SensorsClient.self] = newValue }
    }
}
