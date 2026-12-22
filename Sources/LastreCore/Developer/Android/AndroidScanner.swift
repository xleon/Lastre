import Foundation

/// Finds what can be freed from the Android emulator, the Android SDK and Gradle: Quick Boot
/// snapshots, system images no AVD uses, the Gradle cache and old distributions, and NDK versions.
/// Everything is removed by deleting folders; `sdkmanager` and `emulator` are never run.
public struct AndroidScanner: CleanupScanner {
    public static let id = "android"
    public var id: String { Self.id }

    private let home: URL
    private let runner: any CommandRunning
    private let sizer: @Sendable (URL) throws -> Int64
    private let volumeMounted: @Sendable (String) -> Bool
    private let minItemBytes: Int64

    static let snapshotsCategory = "android.snapshots"
    static let imagesCategory = "android.systemImages"
    static let gradleCacheCategory = "android.gradleCache"
    static let gradleDistsCategory = "android.gradleDists"
    static let ndkCategory = "android.ndk"

    /// Gradle's wrapper, its daemon and the Kotlin daemon, which runs on jars from `~/.gradle/caches`.
    static let gradlePattern = #"org\.gradle\.(launcher|wrapper)|gradle-wrapper\.jar|KotlinCompileDaemon"#

    public init(
        home: URL,
        runner: any CommandRunning = ProcessRunner(),
        sizer: @escaping @Sendable (URL) throws -> Int64 = DirectorySizer.allocatedBytes(of:),
        volumeMounted: @escaping @Sendable (String) -> Bool = DerivedDataScanner.isVolumeMounted(forPath:),
        minItemBytes: Int64 = 20 * 1_048_576
    ) {
        self.home = home
        self.runner = runner
        self.sizer = sizer
        self.volumeMounted = volumeMounted
        self.minItemBytes = minItemBytes
    }

    // MARK: Scan

    public func scan() async throws -> [CleanupCategory] {
        let paths = AndroidPaths(home: home)
        let avds = readAVDs(paths)
        let running = await runningEmulators(known: avds.knownIDs)
        let gradleLock: LockReason? = await isGradleRunning() ? .inUse : nil

        var snapshots: [CleanupItem] = []
        var seen: Set<URL> = []
        for avd in avds.listed {
            let folder = avd.folder.appending(path: "snapshots/default_boot")
            guard seen.insert(folder).inserted else { continue }
            let ids = avds.ids(forSnapshot: folder)
            let lock: LockReason? = running.includes(anyOf: ids) ? .emulatorRunning : nil
            if let item = try await item(
                Self.snapshotsCategory, .verbatim(avd.name), lock: lock,
                action: .removeDirectory(folder), paths: paths) {
                snapshots.append(item)
            }
        }

        var images: [CleanupItem] = []
        if let used = avds.usedImages {
            for folder in systemImages(paths) where !used.contains(PathGuard.resolve(folder).path) {
                let parts = Array(folder.pathComponents.suffix(3))
                if let item = try await item(
                    Self.imagesCategory, .verbatim(parts[0]), detail: [parts[1], parts[2]],
                    action: .removeDirectory(folder), paths: paths) {
                    images.append(item)
                }
            }
        }

        var cache: [CleanupItem] = []
        if let item = try await item(
            Self.gradleCacheCategory, .localized(key: "Gradle cache", count: nil), lock: gradleLock,
            action: .emptyDirectory(paths.gradle.appending(path: "caches")), paths: paths) {
            cache.append(item)
        }

        var dists: [CleanupItem] = []
        for dist in oldGradleDists(paths) {
            if let item = try await item(
                Self.gradleDistsCategory, .verbatim("Gradle \(dist.label)"), detail: [dist.type], lock: gradleLock,
                action: .removeDirectory(dist.folder), paths: paths) {
                dists.append(item)
            }
        }

        var ndks: [CleanupItem] = []
        for folder in folders(in: paths.sdk.appending(path: "ndk")) {
            if let item = try await item(
                Self.ndkCategory, .verbatim("NDK \(folder.lastPathComponent)"), lock: gradleLock,
                action: .removeDirectory(folder), paths: paths) {
                ndks.append(item)
            }
        }

        return [
            CleanupCategory(id: Self.snapshotsCategory, isSafe: true, items: Self.largestFirst(snapshots)),
            CleanupCategory(id: Self.imagesCategory, isSafe: true, items: Self.largestFirst(images)),
            CleanupCategory(id: Self.gradleCacheCategory, isSafe: true, items: cache),
            CleanupCategory(id: Self.gradleDistsCategory, isSafe: true, items: Self.largestFirst(dists)),
            CleanupCategory(id: Self.ndkCategory, isSafe: false, items: Self.largestFirst(ndks)),
        ].filter { !$0.items.isEmpty }
    }

    /// The item for a folder, or nil if `PathGuard` would reject it or it is too small to list.
    private func item(
        _ category: String, _ name: CleanupName, detail: [String] = [], lock: LockReason? = nil,
        action: CleanupAction, paths: AndroidPaths
    ) async throws -> CleanupItem? {
        try Task.checkCancellation()
        let folder: URL
        switch action {
        case let .emptyDirectory(url), let .removeDirectory(url): folder = url
        case .simctl, .gitWorktreeRemove, .removeBuildFolder, .toolCommand: return nil
        }
        guard paths.allows(action) else { return nil }
        let bytes = try await size(of: folder)
        guard bytes >= minItemBytes else { return nil }
        return CleanupItem(
            id: category + ":" + folder.path, name: name, detail: detail, bytes: bytes, lock: lock,
            actions: [action])
    }

    // MARK: Revalidation

    public func revalidate(_ items: [CleanupItem]) async -> [CleanupItem.ID: LockReason] {
        let paths = AndroidPaths(home: home)
        let avds = readAVDs(paths)
        let running = await runningEmulators(known: avds.knownIDs)
        let gradleRunning = await isGradleRunning()

        var locks: [CleanupItem.ID: LockReason] = [:]
        for item in items {
            switch item.actions.first {
            case let .removeDirectory(folder)? where item.id.hasPrefix(Self.snapshotsCategory + ":"):
                // With no `.ini` left for the folder there's no telling which emulator it belongs to.
                let ids = avds.ids(forSnapshot: folder)
                if running.includes(anyOf: ids) {
                    locks[item.id] = .emulatorRunning
                } else if ids.isEmpty {
                    locks[item.id] = .inUse
                }
            case let .removeDirectory(folder)? where item.id.hasPrefix(Self.imagesCategory + ":"):
                if avds.usedImages?.contains(PathGuard.resolve(folder).path) != false { locks[item.id] = .inUse }
            default:
                if gradleRunning { locks[item.id] = .inUse }
            }
        }
        return locks
    }

    // MARK: AVDs

    private struct AVD {
        /// What `emulator -avd` receives: the name of the `.ini` file.
        var id: String
        var name: String
        /// Resolved.
        var folder: URL
    }

    private struct AVDs {
        /// Those whose folder is directly in `~/.android/avd`: the only ones whose snapshot is offered.
        var listed: [AVD] = []
        /// The name of every `.ini`, lowercased.
        var knownIDs: Set<String> = []
        /// The paths of the system images some AVD uses, resolved, or nil when that can't be known.
        var usedImages: Set<String>?

        func ids(forSnapshot folder: URL) -> Set<String> {
            Set(listed.filter { $0.folder.appending(path: "snapshots/default_boot").path == folder.path }.map(\.id))
        }
    }

    private func readAVDs(_ paths: AndroidPaths) -> AVDs {
        var avds = AVDs()
        var used: Set<String> = []
        var known = true

        let entries: [URL]
        do {
            entries = try FileManager.default.contentsOfDirectory(at: paths.avd, includingPropertiesForKeys: nil)
                .sorted { $0.path < $1.path }
        } catch {
            // No AVDs at all, unless the folder is there and can't be read.
            let link = home.appending(path: ".android/avd")
            let missing = !FileManager.default.fileExists(atPath: paths.avd.path) && !isBehindBrokenLink(link)
            avds.usedImages = missing ? [] : nil
            return avds
        }

        for ini in entries where ini.pathExtension == "ini" {
            let id = ini.deletingPathExtension().lastPathComponent
            avds.knownIDs.insert(id.lowercased())
            guard let path = Self.properties(of: ini)?["path"], !path.isEmpty else {
                known = false
                continue
            }
            let folder = URL(filePath: path)
            guard volumeMounted(path), !isBehindBrokenLink(folder) else {
                known = false
                continue
            }
            // A deleted AVD leaves its `.ini` behind.
            guard FileManager.default.fileExists(atPath: folder.path) else { continue }
            let resolved = PathGuard.resolve(folder)
            let config = Self.properties(of: resolved.appending(path: "config.ini"))
            if let images = config.flatMap({ Self.images(in: $0, sdk: paths.sdk) }) {
                used.formUnion(images)
            } else {
                known = false
            }
            guard resolved.pathExtension == "avd",
                  resolved.deletingLastPathComponent().path == paths.avd.path
            else { continue }
            let displayName = config?["avd.ini.displayname"].flatMap { $0.isEmpty ? nil : $0 }
            avds.listed.append(AVD(id: id, name: displayName ?? id, folder: resolved))
        }

        // AVD folders without an `.ini` still count for the images.
        for folder in entries where folder.pathExtension == "avd" {
            let config = Self.properties(of: folder.appending(path: "config.ini"))
            if let images = config.flatMap({ Self.images(in: $0, sdk: paths.sdk) }) {
                used.formUnion(images)
            } else {
                known = false
            }
        }

        avds.usedImages = known ? used : nil
        return avds
    }

    /// The `key=value` lines of an `.ini` file, or nil if it can't be read.
    private static func properties(of file: URL) -> [String: String]? {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return nil }
        var properties: [String: String] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            guard let equals = line.firstIndex(of: "=") else { continue }
            let key = line[..<equals].trimmingCharacters(in: .whitespaces)
            properties[key] = line[line.index(after: equals)...].trimmingCharacters(in: .whitespaces)
        }
        return properties
    }

    /// The folders of the `image.sysdir.N` keys, resolved and without the trailing slash. Nil if there
    /// are none: every AVD has one, so the file is incomplete.
    private static func images(in config: [String: String], sdk: URL) -> [String]? {
        let images = config
            .filter { $0.key.hasPrefix("image.sysdir.") && !$0.value.isEmpty }
            .map { entry in
                PathGuard.resolve(
                    entry.value.hasPrefix("/") ? URL(filePath: entry.value) : sdk.appending(path: entry.value)).path
            }
        return images.isEmpty ? nil : images
    }

    /// A symlink on the way to `url` that leads nowhere, as with a disk that isn't mounted.
    private func isBehindBrokenLink(_ url: URL) -> Bool {
        var current = url.standardizedFileURL
        while current.pathComponents.count > 1 {
            if (try? FileManager.default.destinationOfSymbolicLink(atPath: current.path)) != nil,
               !FileManager.default.fileExists(atPath: current.path) {
                return true
            }
            current.deleteLastPathComponent()
        }
        return false
    }

    // MARK: SDK and Gradle

    private func systemImages(_ paths: AndroidPaths) -> [URL] {
        folders(in: paths.sdk.appending(path: "system-images"))
            .flatMap { folders(in: $0) }
            .flatMap { folders(in: $0) }
    }

    private struct GradleDist {
        var folder: URL
        var version: [Int]
        /// The version with its suffix (`9.6.0-rc-1`).
        var label: String
        var type: String
    }

    /// Every distribution but those of the highest version.
    private func oldGradleDists(_ paths: AndroidPaths) -> [GradleDist] {
        let pattern = /gradle-(\d+(?:\.\d+)*)(-.+)?-(all|bin)/
        let dists: [GradleDist] = folders(in: paths.gradle.appending(path: "wrapper/dists")).compactMap { folder in
            guard let match = folder.lastPathComponent.wholeMatch(of: pattern) else { return nil }
            var version = match.1.split(separator: ".").map { Int($0) ?? .max }
            // `9.5` and `9.5.0` are the same version.
            while version.last == 0 { version.removeLast() }
            return GradleDist(
                folder: folder, version: version, label: String(match.1) + String(match.2 ?? ""),
                type: String(match.3))
        }
        guard let highest = dists.map(\.version).max(by: { $0.lexicographicallyPrecedes($1) }) else { return [] }
        return dists.filter { $0.version != highest }
    }

    /// The folders directly inside `url`; symlinks are left out.
    private func folders(in url: URL) -> [URL] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []
        return names.sorted().compactMap { name in
            let child = url.appending(path: name, directoryHint: .notDirectory)
            let type = try? FileManager.default.attributesOfItem(atPath: child.path)[.type] as? FileAttributeType
            return type == .typeDirectory ? child : nil
        }
    }

    // MARK: Processes

    private enum RunningEmulators {
        /// Lowercased ids: the default macOS volume ignores case, so `-avd pixel` starts `Pixel`.
        case only(Set<String>)
        /// `pgrep` failed, or an emulator's AVD can't be read from its command line or has no `.ini`.
        case unknown

        func includes(anyOf ids: Set<String>) -> Bool {
            switch self {
            case let .only(running): ids.contains { running.contains($0.lowercased()) }
            case .unknown: true
            }
        }
    }

    /// The AVDs of the running emulators. The `*.lock` files also exist while they are stopped.
    private func runningEmulators(known: Set<String>) async -> RunningEmulators {
        guard let result = await pgrep(["-lf", "qemu-system"]) else { return .unknown }
        if result.status == 1 { return .only([]) }
        guard result.status == 0 else { return .unknown }
        var ids: Set<String> = []
        for line in result.stdout.split(whereSeparator: \.isNewline) {
            let words = line.split(whereSeparator: \.isWhitespace).map(String.init)
            if let flag = words.firstIndex(of: "-avd"), flag + 1 < words.count {
                ids.insert(words[flag + 1].lowercased())
            } else if let word = words.first(where: { $0.hasPrefix("@") && $0.count > 1 }) {
                ids.insert(word.dropFirst().lowercased())
            } else {
                return .unknown
            }
        }
        return ids.isSubset(of: known) ? .only(ids) : .unknown
    }

    /// Anything but "nothing matched" counts as running.
    private func isGradleRunning() async -> Bool {
        await pgrep(["-f", Self.gradlePattern])?.status != 1
    }

    private func pgrep(_ arguments: [String]) async -> CommandResult? {
        try? await runner.run(URL(filePath: "/usr/bin/pgrep"), arguments, timeout: .seconds(5))
    }

    // MARK: Helpers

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
