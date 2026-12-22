import Foundation

/// Finds what package managers can download or unpack again: uv, npm, Homebrew, Pub, Bun and Cargo,
/// as specified in `docs/DESIGN.md`. One item per installed tool, deleted with the tool's own command;
/// Cargo has none, so its extracted sources are emptied.
public struct PackageCachesScanner: CleanupScanner {
    public static let id = "packageCaches"
    public var id: String { Self.id }

    private let home: URL
    private let runner: any CommandRunning
    private let locate: @Sendable (ToolCommand) -> URL?
    private let sizer: @Sendable (URL) throws -> Int64
    private let minItemBytes: Int64

    static let uvID = "packages.uv"
    static let npmID = "packages.npm"
    static let brewID = "packages.homebrew"
    static let pubID = "packages.pub"
    static let pubGlobalID = "packages.pub.global"
    static let bunID = "packages.bun"
    static let cargoID = "packages.cargo"

    public init(
        home: URL,
        runner: any CommandRunning = ProcessRunner(),
        locate: (@Sendable (ToolCommand) -> URL?)? = nil,
        sizer: @escaping @Sendable (URL) throws -> Int64 = DirectorySizer.allocatedBytes(of:),
        minItemBytes: Int64 = 20 * 1_048_576
    ) {
        self.home = home
        self.runner = runner
        self.locate = locate ?? { ToolCommand.locate($0, home: home) }
        self.sizer = sizer
        self.minItemBytes = minItemBytes
    }

    // MARK: Paths

    private var uvCache: URL { home.appending(path: ".cache/uv") }
    private var npmCache: URL { home.appending(path: ".npm/_cacache") }
    private var brewCache: URL { home.appending(path: "Library/Caches/Homebrew") }
    private var pubCache: URL { home.appending(path: ".pub-cache") }
    private var bunCache: URL { home.appending(path: ".bun/install/cache") }
    private var cargoSources: URL { home.appending(path: ".cargo/registry/src") }

    // MARK: Scan

    public func scan() async throws -> [CleanupCategory] {
        var safe: [CleanupItem] = []
        var review: [CleanupItem] = []

        if let item = try await commandItem(Self.uvID, "uv", uvCache, .uvCacheClean) { safe.append(item) }
        if let item = try await commandItem(Self.npmID, "npm", npmCache, .npmCacheClean) { safe.append(item) }
        if let item = try await brewItem() { safe.append(item) }
        if var item = try await commandItem(Self.pubID, "Pub", pubCache, .pubCacheClean) {
            if hasGlobalPackages() {
                item.id = Self.pubGlobalID
                review.append(item)
            } else {
                safe.append(item)
            }
        }
        if let item = try await commandItem(Self.bunID, "Bun", bunCache, .bunCacheRemove) { safe.append(item) }
        if let bytes = try await measure(cargoSources) {
            safe.append(CleanupItem(
                id: Self.cargoID, name: .verbatim("Cargo"), detail: [abbreviated(cargoSources)], bytes: bytes,
                actions: [.emptyDirectory(cargoSources)]))
        }

        let locks = await revalidate(safe + review)
        for index in safe.indices { safe[index].lock = locks[safe[index].id] }
        for index in review.indices { review[index].lock = locks[review[index].id] }

        return [
            CleanupCategory(id: "packages.safe", isSafe: true, items: safe.sorted { ($1.bytes, $0.id) < ($0.bytes, $1.id) }),
            CleanupCategory(id: "packages.review", isSafe: false, items: review),
        ].filter { !$0.items.isEmpty }
    }

    /// The item of a tool with its own command. The size comes first: looking for the binary may
    /// start a login shell, so it only happens for a folder worth listing.
    private func commandItem(
        _ id: String, _ name: String, _ folder: URL, _ command: ToolCommand
    ) async throws -> CleanupItem? {
        guard let bytes = try await measure(folder),
              await ToolCommand.offPool(command, locate) != nil
        else { return nil }
        return CleanupItem(
            id: id, name: .verbatim(name), detail: [abbreviated(folder)], bytes: bytes,
            actions: [.toolCommand(command)])
    }

    /// The folder's size, or nil if it is a symlink or under the threshold.
    private func measure(_ folder: URL) async throws -> Int64? {
        try Task.checkCancellation()
        guard !isSymlink(folder) else { return nil }
        let sizer = sizer
        let task = Task.detached(priority: .utility) { try sizer(folder) }
        let bytes = try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
        return bytes >= minItemBytes ? bytes : nil
    }

    /// Homebrew removes old versions too, which aren't in its cache folder: only `brew` knows how much.
    private func brewItem() async throws -> CleanupItem? {
        try Task.checkCancellation()
        guard let brew = await ToolCommand.offPool(.brewCleanup, locate) else { return nil }
        let result = try? await runner.run(
            URL(filePath: "/usr/bin/env"),
            ToolCommand.brewCleanup.invocation(executable: brew, home: home, extraArguments: ["--dry-run"]),
            timeout: .seconds(60))
        try Task.checkCancellation()
        guard let result, result.status == 0, let bytes = Self.freedBytes(inDryRun: result.stdout),
              bytes >= minItemBytes
        else { return nil }
        return CleanupItem(
            id: Self.brewID, name: .localized(key: "Homebrew old versions and downloads", count: nil),
            detail: [abbreviated(brewCache)], bytes: bytes, actions: [.toolCommand(.brewCleanup)])
    }

    /// Reads "This operation would free approximately 572.5MB of disk space." (decimal units).
    static func freedBytes(inDryRun output: String) -> Int64? {
        guard let match = output.firstMatch(of: /approximately ([0-9.]+)(B|KB|MB|GB) of disk space/),
              let number = Double(match.1)
        else { return nil }
        let unit: Double = switch match.2 {
        case "KB": 1e3
        case "MB": 1e6
        case "GB": 1e9
        default: 1
        }
        return Int64(number * unit)
    }

    // MARK: Revalidation

    /// Locks what its tool may be using. Also a Pub item listed as safe whose cache has globally
    /// activated packages by now, Bun while projects may link into its cache, and any folder that has
    /// become a symlink.
    public func revalidate(_ items: [CleanupItem]) async -> [CleanupItem.ID: LockReason] {
        var locks: [CleanupItem.ID: LockReason] = [:]
        for item in items {
            let inUse: Bool
            switch item.id {
            case Self.uvID:
                // `uvx` too: the environments it runs from live in the cache.
                if isSymlink(uvCache) { inUse = true } else { inUse = await isRunning("uv|uvx") }
            case Self.pubID, Self.pubGlobalID:
                if isSymlink(pubCache) || (item.id == Self.pubID && hasGlobalPackages()) {
                    inUse = true
                } else {
                    inUse = await isRunning("dart|dartvm|dartaotruntime")
                }
            case Self.cargoID:
                if isSymlink(cargoSources) { inUse = true } else { inUse = await isRunning("cargo") }
            case Self.npmID: inUse = isSymlink(npmCache)
            // `bun pm cache rm` also deletes `links`, the global virtual store that projects'
            // `node_modules` point into.
            case Self.bunID: inUse = isSymlink(bunCache) || hasContents(bunCache.appending(path: "links"))
            default: inUse = false
            }
            if inUse { locks[item.id] = .inUse }
        }
        return locks
    }

    /// `pgrep -x` exits with 1 when nothing matches. Anything else, or no answer, counts as running.
    private func isRunning(_ pattern: String) async -> Bool {
        let result = try? await runner.run(URL(filePath: "/usr/bin/pgrep"), ["-x", pattern], timeout: .seconds(5))
        return result?.status != 1
    }

    // MARK: Helpers

    /// Whether `pub global activate` installed anything.
    private func hasGlobalPackages() -> Bool {
        hasContents(pubCache.appending(path: "global_packages"))
    }

    /// Whether the folder exists and isn't empty. One that can't be read counts as if so.
    private func hasContents(_ folder: URL) -> Bool {
        guard FileManager.default.fileExists(atPath: folder.path) else { return false }
        let children = try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
        return children?.isEmpty != true
    }

    private func isSymlink(_ url: URL) -> Bool {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        return attributes?[.type] as? FileAttributeType == .typeSymbolicLink
    }

    private func abbreviated(_ folder: URL) -> String {
        "~" + folder.path.dropFirst(home.path.count)
    }
}
