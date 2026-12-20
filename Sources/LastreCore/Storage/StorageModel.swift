import Foundation
import Observation

/// Storage usage of the startup volume. Re-read at most every `minimumInterval`.
@MainActor @Observable
public final class StorageModel: MetricSource {
    public private(set) var usage: StorageUsage?

    @ObservationIgnored private let reader: StorageReader
    @ObservationIgnored private let minimumInterval: TimeInterval
    @ObservationIgnored private var lastRead: Date?

    public init(reader: StorageReader = StorageReader(), minimumInterval: TimeInterval = 30) {
        self.reader = reader
        self.minimumInterval = minimumInterval
    }

    public func sample() async {
        if let lastRead, Date().timeIntervalSince(lastRead) < minimumInterval { return }
        lastRead = Date()
        let reader = reader
        let value = await Task.detached { reader.read() }.value
        if let value { usage = value }
    }
}
