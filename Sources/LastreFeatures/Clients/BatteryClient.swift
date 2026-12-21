import ComposableArchitecture
import LastreCore

/// The internal battery, or `nil` on a Mac without one.
@DependencyClient
public struct BatteryClient: Sendable {
    public var read: @Sendable () async -> BatteryStatus?
    /// Cycles, maximum capacity and condition; `nil` when there is nothing to show.
    public var health: @Sendable () async -> BatteryHealth?
}

extension BatteryClient: DependencyKey {
    public static let liveValue: BatteryClient = {
        let reader = BatteryReader()
        let healthReader = BatteryHealthReader()
        return BatteryClient(
            read: { await Task.detached { reader.read() }.value },
            health: { await healthReader.read() }
        )
    }()
}

extension DependencyValues {
    public var battery: BatteryClient {
        get { self[BatteryClient.self] }
        set { self[BatteryClient.self] = newValue }
    }
}
