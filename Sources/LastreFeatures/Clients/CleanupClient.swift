import ComposableArchitecture
import Foundation
import LastreCore

/// What a deletion batch reports while it runs.
public enum CleanupEvent: Sendable, Equatable {
    case progress(CleanupProgress)
    case finished(CleanupReport)
}

/// The Development block's access to the disk: the scanners each section registers, the on-disk cache
/// and the (single, serial) executor.
public struct CleanupClient: Sendable {
    /// Ids of the registered scanners, in display order.
    public var scannerIDs: @Sendable () -> [String]
    /// Scans one section and applies the Xcode lock to its sensitive categories.
    public var scan: @Sendable (_ scannerID: String) async throws -> [CleanupCategory]
    public var loadCache: @Sendable () async -> [String: CleanupSnapshot]
    public var saveCache: @Sendable (_ scannerID: String, _ snapshot: CleanupSnapshot) async -> Void
    /// Deletes what `categories` holds (only what was selected). The stream ends with `.finished`.
    public var clean: @Sendable (_ scannerID: String, _ categories: [CleanupCategory]) -> AsyncStream<CleanupEvent>

    public init(
        scannerIDs: @escaping @Sendable () -> [String],
        scan: @escaping @Sendable (String) async throws -> [CleanupCategory],
        loadCache: @escaping @Sendable () async -> [String: CleanupSnapshot],
        saveCache: @escaping @Sendable (String, CleanupSnapshot) async -> Void,
        clean: @escaping @Sendable (String, [CleanupCategory]) -> AsyncStream<CleanupEvent>
    ) {
        self.scannerIDs = scannerIDs
        self.scan = scan
        self.loadCache = loadCache
        self.saveCache = saveCache
        self.clean = clean
    }
}

extension CleanupClient {
    /// The scanners of the app. Each section of the Development block adds its own here, one line.
    static func registeredScanners() -> [any CleanupScanner] {
        var scanners: [any CleanupScanner] = []
        scanners.append(SimulatorScanner(home: FileManager.default.homeDirectoryForCurrentUser))
        // Debug aid: `LASTRE_FAKE_CLEANUP=1` shows canned data to exercise the UI without touching the disk.
        if ProcessInfo.processInfo.environment["LASTRE_FAKE_CLEANUP"] != nil {
            scanners.append(FakeCleanupScanner())
        }
        return scanners
    }

    /// Wires a list of scanners to the real cache, executor and Xcode check.
    static func live(scanners: [any CleanupScanner], cacheDirectory: URL, home: URL) -> CleanupClient {
        let byID = Dictionary(scanners.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let runner = ProcessRunner()
        let xcode = PgrepXcodeStatus(runner: runner)
        let executor = CleanupExecutor(pathGuard: PathGuard(home: home), runner: runner, xcode: xcode)
        let cache = CleanupCache(directory: cacheDirectory)
        return CleanupClient(
            scannerIDs: { scanners.map(\.id) },
            scan: { id in
                guard let scanner = byID[id] else { return [] }
                let categories = try await scanner.scan()
                let xcodeRunning = await xcode.isRunning()
                return categories.map { $0.locking(xcodeRunning: xcodeRunning) }
            },
            loadCache: { await cache.load() },
            saveCache: { id, snapshot in await cache.save(snapshot, for: id) },
            clean: { id, categories in
                AsyncStream { continuation in
                    guard let scanner = byID[id] else {
                        continuation.yield(.finished(CleanupReport()))
                        continuation.finish()
                        return
                    }
                    let task = Task {
                        let report = await executor.clean(categories, using: scanner) {
                            continuation.yield(.progress($0))
                        }
                        continuation.yield(.finished(report))
                        continuation.finish()
                    }
                    continuation.onTermination = { _ in task.cancel() }
                }
            }
        )
    }
}

extension CleanupClient: DependencyKey {
    public static let liveValue: CleanupClient = {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? home.appending(path: "Library/Caches")
        return .live(scanners: registeredScanners(), cacheDirectory: caches.appending(path: "Lastre"), home: home)
    }()

    public static let previewValue: CleanupClient = {
        let scanner = FakeCleanupScanner()
        let executor = CleanupExecutor(
            pathGuard: PathGuard(home: URL(filePath: "/nonexistent")),
            xcode: PgrepXcodeStatus())
        return CleanupClient(
            scannerIDs: { [scanner.id] },
            scan: { _ in try await scanner.scan() },
            loadCache: { [:] },
            saveCache: { _, _ in },
            clean: { _, categories in
                AsyncStream { continuation in
                    let task = Task {
                        let report = await executor.clean(categories, using: scanner) { continuation.yield(.progress($0)) }
                        continuation.yield(.finished(report))
                        continuation.finish()
                    }
                    continuation.onTermination = { _ in task.cancel() }
                }
            }
        )
    }()

    public static let testValue = CleanupClient(
        scannerIDs: unimplemented("CleanupClient.scannerIDs", placeholder: []),
        scan: unimplemented("CleanupClient.scan", placeholder: []),
        loadCache: unimplemented("CleanupClient.loadCache", placeholder: [:]),
        saveCache: unimplemented("CleanupClient.saveCache"),
        clean: unimplemented("CleanupClient.clean", placeholder: AsyncStream { $0.finish() })
    )
}

extension DependencyValues {
    public var cleanup: CleanupClient {
        get { self[CleanupClient.self] }
        set { self[CleanupClient.self] = newValue }
    }
}
