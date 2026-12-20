import ComposableArchitecture
import LastreCore

@DependencyClient
public struct StorageClient: Sendable {
    public var read: @Sendable () async -> StorageUsage?
}

extension StorageClient: DependencyKey {
    public static let liveValue: StorageClient = {
        let reader = StorageReader()
        return StorageClient(read: { await Task.detached { reader.read() }.value })
    }()
}

extension DependencyValues {
    public var storage: StorageClient {
        get { self[StorageClient.self] }
        set { self[StorageClient.self] = newValue }
    }
}
