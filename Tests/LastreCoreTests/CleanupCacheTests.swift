import Foundation
import Testing
@testable import LastreCore

@Suite struct CleanupCacheTests {
    static func tempDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static let snapshot = CleanupSnapshot(
        scannedAt: Date(timeIntervalSince1970: 1_000),
        categories: [CleanupCategory(id: "c", isSafe: true, items: [
            CleanupItem(id: "i", name: .verbatim("n"), bytes: 5, actions: [.removeDirectory(URL(filePath: "/x"))]),
        ])])

    @Test func roundTripKeepsEverySection() async throws {
        let directory = try Self.tempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = CleanupCache(directory: directory)
        await cache.save(Self.snapshot, for: "simulators")
        await cache.save(Self.snapshot, for: "worktrees")
        let loaded = await CleanupCache(directory: directory).load()
        #expect(loaded == ["simulators": Self.snapshot, "worktrees": Self.snapshot])
    }

    @Test func missingFileIsEmpty() async throws {
        let directory = try Self.tempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        #expect(await CleanupCache(directory: directory).load().isEmpty)
    }

    @Test func corruptJSONIsIgnoredAndOverwritten() async throws {
        let directory = try Self.tempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        try Data("{not json".utf8).write(to: directory.appending(path: "cleanup.json"))
        let cache = CleanupCache(directory: directory)
        #expect(await cache.load().isEmpty)
        await cache.save(Self.snapshot, for: "a")
        #expect(await cache.load().count == 1)
    }

    @Test func otherVersionIsIgnored() async throws {
        let directory = try Self.tempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        try Data(#"{"version": 99, "sections": {}}"#.utf8).write(to: directory.appending(path: "cleanup.json"))
        #expect(await CleanupCache(directory: directory).load().isEmpty)
    }

    @Test func staleAfterTenMinutes() {
        let snapshot = Self.snapshot
        let scanned = snapshot.scannedAt
        #expect(!snapshot.isStale(now: scanned.addingTimeInterval(599)))
        #expect(snapshot.isStale(now: scanned.addingTimeInterval(600)))
    }
}
