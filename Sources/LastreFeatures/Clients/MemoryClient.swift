import ComposableArchitecture
import LastreCore

@DependencyClient
public struct MemoryClient: Sendable {
    public var read: @Sendable () async -> MemorySnapshot?
}

extension MemoryClient: DependencyKey {
    public static let liveValue: MemoryClient = {
        let reader = MemoryReader()
        return MemoryClient(read: { await Task.detached { reader.read() }.value })
    }()
}

extension DependencyValues {
    public var memory: MemoryClient {
        get { self[MemoryClient.self] }
        set { self[MemoryClient.self] = newValue }
    }
}
