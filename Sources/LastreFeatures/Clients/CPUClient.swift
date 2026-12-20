import ComposableArchitecture
import LastreCore

/// Tick counters plus load average, and the performance/efficiency core layout.
@DependencyClient
public struct CPUClient: Sendable {
    public var read: @Sendable () async -> CPUSample = { CPUSample(ticks: [], load: LoadAverage(one: 0, five: 0, fifteen: 0)) }
    public var topology: @Sendable () async -> [CoreKind] = { [] }
}

extension CPUClient: DependencyKey {
    public static let liveValue: CPUClient = {
        let reader = CPUReader()
        return CPUClient(
            read: { await Task.detached { reader.sample() }.value },
            topology: { await Task.detached { reader.topology() }.value }
        )
    }()
}

extension DependencyValues {
    public var cpu: CPUClient {
        get { self[CPUClient.self] }
        set { self[CPUClient.self] = newValue }
    }
}
