import ComposableArchitecture
import LastreCore

/// Interface byte counters with the monotonic time of the reading.
public struct NetworkClient: Sendable {
    public var sample: @Sendable () async -> NetworkSample
    /// What each process has received, for the Macs that don't count it per interface. `nil` if it can't be read.
    public var processTraffic: @Sendable () async -> ProcessTraffic?

    public init(
        sample: @escaping @Sendable () async -> NetworkSample,
        processTraffic: @escaping @Sendable () async -> ProcessTraffic? = { nil }
    ) {
        self.sample = sample
        self.processTraffic = processTraffic
    }
}

extension NetworkClient: DependencyKey {
    public static let liveValue: NetworkClient = {
        let reader = NetworkReader()
        let processes = ProcessTrafficReader()
        return NetworkClient(
            sample: { await Task.detached { reader.sample() }.value },
            processTraffic: { await processes.read() }
        )
    }()

    public static let testValue = NetworkClient(
        sample: unimplemented("NetworkClient.sample", placeholder: NetworkSample(counters: [], uptimeNanos: 0))
    )
}

extension DependencyValues {
    public var network: NetworkClient {
        get { self[NetworkClient.self] }
        set { self[NetworkClient.self] = newValue }
    }
}
