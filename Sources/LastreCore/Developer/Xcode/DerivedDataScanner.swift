import Foundation

/// Finds what can be freed from Xcode's DerivedData, following `dev-disk-cleanup.sh`: folders of
/// projects that no longer exist (orphaned), folders of projects that do (live: the next build is a
/// full one) and the shared build and package caches.
public struct DerivedDataScanner: CleanupScanner {
    public static let id = "derivedData"
    public var id: String { Self.id }

    private let home: URL
    private let sizer: @Sendable (URL) throws -> Int64
    private let fileExists: @Sendable (String) -> Bool
    private let volumeMounted: @Sendable (String) -> Bool
    private let minItemBytes: Int64

    static let orphanPrefix = "dd.orphan."
    static let livePrefix = "dd.live."
    static let cachePrefix = "dd.cache."

    /// `minItemBytes` is the script's `MIN_ITEM_MB`; tests inject a smaller one, a fake file system
    /// check and a fake volume check.
    public init(
        home: URL,
        sizer: @escaping @Sendable (URL) throws -> Int64 = DirectorySizer.allocatedBytes(of:),
        fileExists: @escaping @Sendable (String) -> Bool = { FileManager.default.fileExists(atPath: $0) },
        volumeMounted: @escaping @Sendable (String) -> Bool = DerivedDataScanner.isVolumeMounted(forPath:),
        minItemBytes: Int64 = 20 * 1_048_576
    ) {
        self.home = home
        self.sizer = sizer
        self.fileExists = fileExists
        self.volumeMounted = volumeMounted
        self.minItemBytes = minItemBytes
    }

    // MARK: Paths

    private var developer: URL { home.appending(path: "Library/Developer", directoryHint: .isDirectory) }
    private var derivedData: URL { developer.appending(path: "Xcode/DerivedData", directoryHint: .isDirectory) }

    /// The shared caches in the script's order: id, catalog key and folder.
    private var caches: [(id: String, key: String, folder: URL)] {
        [
            ("module", "Xcode module cache", derivedData.appending(path: "ModuleCache.noindex")),
            ("explicitModules", "Xcode explicit module cache", derivedData.appending(path: "SDKExplicitPrecompiledModules")),
            ("compilation", "Xcode compilation cache", derivedData.appending(path: "CompilationCache.noindex")),
            ("documentation", "Xcode documentation cache", developer.appending(path: "Xcode/DocumentationCache")),
            ("carthage", "Carthage build output",
             home.appending(path: "Library/Caches/org.carthage.CarthageKit/DerivedData")),
            ("swiftpm", "SwiftPM package cache", home.appending(path: "Library/Caches/org.swift.swiftpm")),
        ].map { (id: $0.0, key: $0.1, folder: $0.2) }
    }

    /// A workspace under `/Volumes/<name>` counts as mounted when that volume is there.
    public static func isVolumeMounted(forPath path: String) -> Bool {
        let parts = URL(filePath: path).pathComponents
        guard parts.count > 2, parts[1] == "Volumes" else { return true }
        return FileManager.default.fileExists(atPath: "/Volumes/" + parts[2])
    }

    // MARK: Scan

    public func scan() async throws -> [CleanupCategory] {
        var orphans: [CleanupItem] = []
        var live: [CleanupItem] = []

        let folders = (try? FileManager.default.contentsOfDirectory(
            at: derivedData, includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey],
            options: [])) ?? []
        for folder in folders.sorted(by: { $0.path < $1.path }) {
            try Task.checkCancellation()
            let values = try? folder.resourceValues(forKeys: [.isDirectoryKey, .contentModificationDateKey])
            guard values?.isDirectory == true,
                  let data = try? Data(contentsOf: folder.appending(path: "info.plist")),
                  let info = DerivedDataInfo.parse(data)
            else { continue }
            let bytes = try await size(of: folder)
            guard bytes >= minItemBytes else { continue }

            let isLive = isLive(info.workspace)
            let name = info.workspace.deletingPathExtension().lastPathComponent
            let item = CleanupItem(
                id: (isLive ? Self.livePrefix : Self.orphanPrefix) + folder.lastPathComponent,
                name: .verbatim(name),
                detail: [abbreviated(info.workspace.deletingLastPathComponent())],
                // Only for live folders: how long a project hasn't been built, so unused ones stand out.
                date: isLive ? (info.lastAccessed ?? values?.contentModificationDate) : nil,
                bytes: bytes,
                actions: [.removeDirectory(folder)])
            if isLive { live.append(item) } else { orphans.append(item) }
        }

        var cacheItems: [CleanupItem] = []
        for cache in caches {
            try Task.checkCancellation()
            let bytes = try await size(of: cache.folder)
            guard bytes >= minItemBytes else { continue }
            cacheItems.append(CleanupItem(
                id: Self.cachePrefix + cache.id, name: .localized(key: cache.key, count: nil), bytes: bytes,
                actions: [.emptyDirectory(cache.folder)]))
        }

        return [
            CleanupCategory(id: "orphan_dd", isSafe: true, items: Self.largestFirst(orphans)),
            CleanupCategory(id: "caches", isSafe: true, xcodeSensitive: true, items: cacheItems),
            CleanupCategory(id: "live_dd", isSafe: false, xcodeSensitive: true, items: Self.largestFirst(live)),
        ].filter { !$0.items.isEmpty }
    }

    // MARK: Revalidation

    /// An orphaned folder whose project came back since the scan (a checkout restored, a volume mounted)
    /// is in use again: it's locked rather than deleted.
    public func revalidate(_ items: [CleanupItem]) async -> [CleanupItem.ID: LockReason] {
        var locks: [CleanupItem.ID: LockReason] = [:]
        for item in items where item.id.hasPrefix(Self.orphanPrefix) {
            guard case let .removeDirectory(folder)? = item.actions.first,
                  let data = try? Data(contentsOf: folder.appending(path: "info.plist")),
                  let info = DerivedDataInfo.parse(data)
            else { continue }
            if isLive(info.workspace) { locks[item.id] = .inUse }
        }
        return locks
    }

    // MARK: Helpers

    /// A workspace that exists, or that sits on a volume that isn't mounted right now.
    private func isLive(_ workspace: URL) -> Bool {
        fileExists(workspace.path) || !volumeMounted(workspace.path)
    }

    private func abbreviated(_ folder: URL) -> String {
        let path = folder.path
        let homePath = home.path
        if path == homePath { return "~" }
        if path.hasPrefix(homePath + "/") { return "~" + path.dropFirst(homePath.count) }
        return path
    }

    private static func largestFirst(_ items: [CleanupItem]) -> [CleanupItem] {
        items.sorted { ($1.bytes, $0.id) < ($0.bytes, $1.id) }
    }

    /// The allocated size of `url`, off the caller's executor and cancellable.
    private func size(of url: URL) async throws -> Int64 {
        let sizer = sizer
        let task = Task.detached(priority: .utility) { try sizer(url) }
        return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }
}
