import ComposableArchitecture
import LastreCore

/// The internal battery, or `nil` on a Mac without one.
@DependencyClient
public struct BatteryClient: Sendable {
    public var read: @Sendable () async -> BatteryStatus?
}

extension BatteryClient: DependencyKey {
    public static let liveValue: BatteryClient = {
        let reader = BatteryReader()
        return BatteryClient(read: { await Task.detached { reader.read() }.value })
    }()
}

extension DependencyValues {
    public var battery: BatteryClient {
        get { self[BatteryClient.self] }
        set { self[BatteryClient.self] = newValue }
    }
}
