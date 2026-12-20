import Foundation

/// A scanner with canned data to exercise the UI (previews, tests, `LASTRE_FAKE_CLEANUP=1`).
/// Its actions are empty, so deleting changes nothing on disk; it forgets deleted items instead.
public final class FakeCleanupScanner: CleanupScanner, @unchecked Sendable {
    public let id: String
    private let lock = NSLock()
    private var deleted: Set<CleanupItem.ID> = []
    private let delay: Duration

    public init(id: String = "fake", delay: Duration = .milliseconds(600)) {
        self.id = id
        self.delay = delay
    }

    public func scan() async throws -> [CleanupCategory] {
        try await Task.sleep(for: delay)
        let gone = lock.withLock { deleted }
        let now = Date()
        func item(_ name: String, _ gigabytes: Double, detail: [String] = [], daysAgo: Int? = nil, lock: LockReason? = nil) -> CleanupItem {
            CleanupItem(
                id: "\(id).\(name)",
                name: .verbatim(name),
                detail: detail,
                date: daysAgo.map { now.addingTimeInterval(-Double($0) * 86_400) },
                bytes: Int64(gigabytes * 1_000_000_000),
                lock: lock,
                actions: []
            )
        }
        let categories = [
            CleanupCategory(id: "fake.safe", isSafe: true, items: [
                item("iPhone 16 Pro", 2.4, detail: ["iOS 26.1"]),
                item("iPad Air", 1.1, detail: ["iPadOS 26.1"]),
                item("Apple Watch", 0.6, detail: ["watchOS 26.1"], lock: .booted),
            ]),
            CleanupCategory(id: "fake.review", isSafe: false, xcodeSensitive: true, items: [
                item("Lastre-abc123", 5.8, detail: ["~/Projects/Lastre"], daysAgo: 3),
                item("Nudo-def456", 3.2, detail: ["~/Projects/Nudo"], daysAgo: 41),
            ]),
        ]
        return categories.compactMap { category in
            var category = category
            category.items.removeAll { gone.contains($0.id) }
            return category.items.isEmpty ? nil : category
        }
    }

    public func revalidate(_ items: [CleanupItem]) async -> [CleanupItem.ID: LockReason] {
        [:]
    }

    public func didDelete(_ itemID: CleanupItem.ID) async {
        lock.withLock { _ = deleted.insert(itemID) }
    }
}
