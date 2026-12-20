/// Fixed-capacity ring buffer of the most recent samples of one metric.
public struct History<Value: Sendable>: Sendable {
    public let capacity: Int
    private var storage: [Value] = []
    private var head = 0

    public init(capacity: Int = 60) {
        precondition(capacity > 0, "History capacity must be positive")
        self.capacity = capacity
        storage.reserveCapacity(capacity)
    }

    public mutating func append(_ value: Value) {
        if storage.count < capacity {
            storage.append(value)
        } else {
            storage[head] = value
            head = (head + 1) % capacity
        }
    }

    /// Samples from oldest to newest.
    public var values: [Value] {
        guard head > 0 else { return storage }
        return Array(storage[head...] + storage[..<head])
    }

    public var latest: Value? {
        guard !storage.isEmpty else { return nil }
        return storage[(head + storage.count - 1) % storage.count]
    }

    public var count: Int { storage.count }
    public var isEmpty: Bool { storage.isEmpty }
}

/// Equal when they hold the same samples in the same order, whatever the ring's internal rotation.
extension History: Equatable where Value: Equatable {
    public static func == (lhs: History, rhs: History) -> Bool {
        lhs.capacity == rhs.capacity && lhs.values == rhs.values
    }
}
