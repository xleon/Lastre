import ComposableArchitecture
import LastreCore

/// GPU utilization (0...1), or `nil` when the machine reports none.
@DependencyClient
public struct GPUClient: Sendable {
    public var read: @Sendable () async -> Double?
}

extension GPUClient: DependencyKey {
    public static let liveValue: GPUClient = {
        let reader = GPUReader()
        return GPUClient(read: { await Task.detached { reader.read() }.value })
    }()
}

extension DependencyValues {
    public var gpu: GPUClient {
        get { self[GPUClient.self] }
        set { self[GPUClient.self] = newValue }
    }
}
