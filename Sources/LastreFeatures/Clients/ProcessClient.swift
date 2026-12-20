import ComposableArchitecture
import Darwin
import LastreCore

@DependencyClient
public struct ProcessClient: Sendable {
    public var snapshot: @Sendable () async -> ProcessSnapshot = {
        reportIssue("ProcessClient.snapshot is unimplemented")
        return ProcessSnapshot(time: 0, denied: 0, samples: [:])
    }
    /// Cached per pid in the live value.
    public var identity: @Sendable (_ pid: pid_t) -> AppIdentity = { AppIdentity(name: "\($0)", bundlePath: nil) }
    public var timebase: @Sendable () -> Timebase = { .current }
}

extension ProcessClient: DependencyKey {
    public static let liveValue: ProcessClient = {
        let reader = ProcessReader()
        let cache = LockIsolated<[pid_t: AppIdentity]>([:])
        return ProcessClient(
            snapshot: { await Task.detached { reader.snapshot() }.value },
            identity: { pid in
                if let cached = cache.value[pid] { return cached }
                let identity = AppIdentity.resolve(pid: pid)
                cache.withValue { $0[pid] = identity }
                return identity
            },
            timebase: { .current }
        )
    }()
}

extension DependencyValues {
    public var processes: ProcessClient {
        get { self[ProcessClient.self] }
        set { self[ProcessClient.self] = newValue }
    }
}
