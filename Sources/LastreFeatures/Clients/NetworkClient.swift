import ComposableArchitecture
import LastreCore

/// Interface byte counters with the monotonic time of the reading.
public struct NetworkClient: Sendable {
    public var sample: @Sendable () async -> NetworkSample

    public init(sample: @escaping @Sendable () async -> NetworkSample) {
        self.sample = sample
    }
}

extension NetworkClient: DependencyKey {
    public static let liveValue: NetworkClient = {
        let reader = NetworkReader()
        return NetworkClient(sample: { await Task.detached { reader.sample() }.value })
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
