import ComposableArchitecture
import LastreCore

/// Byte counters of the physical disks with the monotonic time of the reading.
public struct DiskClient: Sendable {
    public var sample: @Sendable () async -> DiskSample

    public init(sample: @escaping @Sendable () async -> DiskSample) {
        self.sample = sample
    }
}

extension DiskClient: DependencyKey {
    public static let liveValue: DiskClient = {
        let reader = DiskReader()
        return DiskClient(sample: { await Task.detached { reader.sample() }.value })
    }()

    public static let testValue = DiskClient(
        sample: unimplemented("DiskClient.sample", placeholder: DiskSample(disks: [:], uptimeNanos: 0))
    )
}

extension DependencyValues {
    public var disk: DiskClient {
        get { self[DiskClient.self] }
        set { self[DiskClient.self] = newValue }
    }
}
