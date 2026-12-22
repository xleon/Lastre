import Foundation

/// Finds what can be freed from the iOS Simulators, following `dev-disk-cleanup.sh`: data of reinstalled
/// apps, logs, SwiftUI preview simulators, simulators without a runtime, large simulators to erase and
/// superseded runtimes. Sizes are measured on disk like the script does, not with `simctl`'s own numbers.
public struct SimulatorScanner: CleanupScanner {
    public static let id = "simulators"
    public var id: String { Self.id }

    private let home: URL
    private let runner: any CommandRunning
    private let sizer: @Sendable (URL) throws -> Int64
    private let minItemBytes: Int64
    private let eraseMinBytes: Int64

    private static let xcrun = URL(filePath: "/usr/bin/xcrun")

    /// `minItemBytes` is the script's `MIN_ITEM_MB` and `eraseMinBytes` its `ERASE_MIN_GB`; tests inject smaller ones.
    public init(
        home: URL,
        runner: any CommandRunning = ProcessRunner(),
        sizer: @escaping @Sendable (URL) throws -> Int64 = DirectorySizer.allocatedBytes(of:),
        minItemBytes: Int64 = 20 * 1_048_576,
        eraseMinBytes: Int64 = 3 * 1_073_741_824
    ) {
        self.home = home
        self.runner = runner
        self.sizer = sizer
        self.minItemBytes = minItemBytes
        self.eraseMinBytes = eraseMinBytes
    }

    // MARK: Ids

    enum Kind: String {
        case dead = "sim.dead."
        case logs = "sim.logs."
        case erase = "sim.erase."
    }

    static let unavailableID = "sim.unavailable"
    static let previewsID = "sim.previews"
    static let runtimePrefix = "sim.runtime."

    private static func deviceItem(_ item: CleanupItem) -> String? {
        for kind in [Kind.dead, .logs, .erase] where item.id.hasPrefix(kind.rawValue) {
            return String(item.id.dropFirst(kind.rawValue.count))
        }
        return nil
    }

    // MARK: Paths

    private var developer: URL { home.appending(path: "Library/Developer", directoryHint: .isDirectory) }
    private var devicesFolder: URL { developer.appending(path: "CoreSimulator/Devices", directoryHint: .isDirectory) }
    private var previewsFolder: URL { developer.appending(path: "Xcode/UserData/Previews", directoryHint: .isDirectory) }

    // MARK: Scan

    public func scan() async throws -> [CleanupCategory] {
        // Without `simctl` there is no way to know which simulator is booted, so nothing is offered.
        let devices = try SimctlDevices.parse(await simctl(["list", "devices", "-j"]))

        var dead: [CleanupItem] = []
        var logs: [CleanupItem] = []
        var erase: [CleanupItem] = []
        var unavailableCount = 0
        var unavailableBytes: Int64 = 0

        for device in devices {
            try Task.checkCancellation()
            let folder = devicesFolder.appending(path: device.udid, directoryHint: .isDirectory)
            guard FileManager.default.fileExists(atPath: folder.path) else { continue }
            if !device.isAvailable {
                unavailableCount += 1
                unavailableBytes += try await size(of: [folder])
                continue
            }
            let lock: LockReason? = device.isShutdown ? nil : .booted
            let detail = [RuntimeName.pretty(device.runtimeID)]
            let deadFolder = folder.appending(path: "data/Library/Caches/com.apple.containermanagerd/Dead", directoryHint: .isDirectory)
            let diagnostics = folder.appending(path: "data/var/db/diagnostics", directoryHint: .isDirectory)
            let uuidtext = folder.appending(path: "data/var/db/uuidtext", directoryHint: .isDirectory)
            let deadBytes = try await size(of: [deadFolder])
            let logBytes = try await size(of: [diagnostics, uuidtext])
            func item(_ kind: Kind, _ bytes: Int64, _ actions: [CleanupAction]) -> CleanupItem {
                CleanupItem(
                    id: kind.rawValue + device.udid, name: .verbatim(device.name), detail: detail,
                    bytes: bytes, lock: lock, actions: actions)
            }
            if deadBytes >= minItemBytes { dead.append(item(.dead, deadBytes, [.emptyDirectory(deadFolder)])) }
            if logBytes >= minItemBytes {
                logs.append(item(.logs, logBytes, [.emptyDirectory(diagnostics), .emptyDirectory(uuidtext)]))
            }
            let rest = try await size(of: [folder]) - deadBytes - logBytes
            if rest >= eraseMinBytes { erase.append(item(.erase, rest, [.simctl(["erase", device.udid])])) }
        }

        var previews: [CleanupItem] = []
        let previewBytes = try await size(of: [previewsFolder])
        if previewBytes >= minItemBytes {
            previews.append(CleanupItem(
                id: Self.previewsID, name: .localized(key: "All preview devices", count: nil), bytes: previewBytes,
                actions: [.simctl(["--set", "previews", "delete", "all"]), .emptyDirectory(previewsFolder)]))
        }

        var unavailable: [CleanupItem] = []
        if unavailableCount > 0 {
            unavailable.append(CleanupItem(
                id: Self.unavailableID, name: .localized(key: "%lld simulators", count: unavailableCount),
                bytes: unavailableBytes, actions: [.simctl(["delete", "unavailable"])]))
        }

        let runtimes = try await supersededRuntimes(devices: devices)

        return [
            CleanupCategory(id: "dead", isSafe: true, items: Self.largestFirst(dead)),
            CleanupCategory(id: "logs", isSafe: true, items: Self.largestFirst(logs)),
            CleanupCategory(id: "previews", isSafe: true, xcodeSensitive: true, items: previews),
            CleanupCategory(id: "unavailable", isSafe: true, items: unavailable),
            CleanupCategory(id: "erase", isSafe: false, items: Self.largestFirst(erase)),
            CleanupCategory(id: "runtimes", isSafe: false, items: runtimes),
        ].filter { !$0.items.isEmpty }
    }

    private func supersededRuntimes(devices: [SimDevice]) async throws -> [CleanupItem] {
        let runtimes: [SimRuntime]
        do {
            runtimes = try SimRuntimes.parse(await simctl(["runtime", "list", "-j"]))
        } catch let error as CleanupScanError {
            // A Xcode that predates `simctl runtime` still has everything else to offer.
            if case .toolMissing = error { throw error }
            return []
        } catch is DecodingError {
            return []
        }
        let booted = Set(devices.filter { !$0.isShutdown }.map(\.runtimeID))
        return SupersededRuntimes.select(runtimes, bootedRuntimeIDs: booted).map { superseded in
            let runtime = superseded.runtime
            var detail: [String] = []
            if let variant = RuntimeName.variant(of: runtime.runtimeIdentifier) { detail.append(variant) }
            detail.append("→ " + RuntimeName.platform(of: runtime.runtimeIdentifier) + " " + superseded.keeping.version)
            return CleanupItem(
                id: Self.runtimePrefix + runtime.identifier,
                name: .verbatim(RuntimeName.platform(of: runtime.runtimeIdentifier) + " " + runtime.version),
                detail: detail, date: runtime.lastUsedAt, bytes: runtime.sizeBytes,
                // The script runs `delete unavailable` after removing runtimes: the devices of a runtime that is gone.
                actions: [.simctl(["runtime", "delete", runtime.identifier]), .simctl(["delete", "unavailable"])])
        }
    }

    private static func largestFirst(_ items: [CleanupItem]) -> [CleanupItem] {
        items.sorted { ($1.bytes, $0.id) < ($0.bytes, $1.id) }
    }

    // MARK: Revalidation

    /// Reads the simulators again, once per call: a simulator that booted since the scan, or a runtime a
    /// booted simulator uses now, gets locked. If `simctl` can't be read, everything that depends on it is locked.
    public func revalidate(_ items: [CleanupItem]) async -> [CleanupItem.ID: LockReason] {
        let deviceItems = items.filter { Self.deviceItem($0) != nil }
        let runtimeItems = items.filter { $0.id.hasPrefix(Self.runtimePrefix) }
        guard !deviceItems.isEmpty || !runtimeItems.isEmpty else { return [:] }

        var locks: [CleanupItem.ID: LockReason] = [:]
        guard let devices = try? SimctlDevices.parse(await simctl(["list", "devices", "-j"])) else {
            for item in deviceItems + runtimeItems { locks[item.id] = .inUse }
            return locks
        }
        let bootedUDIDs = Set(devices.filter { !$0.isShutdown }.map(\.udid))
        for item in deviceItems {
            if let udid = Self.deviceItem(item), bootedUDIDs.contains(udid) { locks[item.id] = .booted }
        }
        guard !runtimeItems.isEmpty else { return locks }

        let bootedRuntimeIDs = Set(devices.filter { !$0.isShutdown }.map(\.runtimeID))
        guard let runtimes = try? SimRuntimes.parse(await simctl(["runtime", "list", "-j"])) else {
            for item in runtimeItems { locks[item.id] = .inUse }
            return locks
        }
        for item in runtimeItems {
            let identifier = String(item.id.dropFirst(Self.runtimePrefix.count))
            guard let runtime = runtimes.first(where: { $0.identifier == identifier }) else { continue }
            if bootedRuntimeIDs.contains(where: { RuntimeName.device($0, uses: runtime.runtimeIdentifier) }) {
                locks[item.id] = .booted
            }
        }
        return locks
    }

    // MARK: Helpers

    /// Runs `xcrun simctl …` and returns its output. `xcrun` failing with exit code 72 (no full Xcode,
    /// only the Command Line Tools) or not launching at all means the tool is missing.
    private func simctl(_ arguments: [String]) async throws -> Data {
        let result: CommandResult
        do {
            result = try await runner.run(Self.xcrun, ["simctl"] + arguments, timeout: .seconds(60))
        } catch CommandError.launchFailed {
            throw CleanupScanError.toolMissing("xcrun")
        } catch CommandError.timedOut {
            throw CleanupScanError.failed("simctl timed out")
        }
        guard result.status == 0 else {
            if result.status == 72 { throw CleanupScanError.toolMissing("simctl") }
            throw CleanupScanError.failed("simctl exited with status \(result.status)")
        }
        return Data(result.stdout.utf8)
    }

    /// The sum of the allocated sizes of `urls`, off the caller's executor and cancellable.
    private func size(of urls: [URL]) async throws -> Int64 {
        let sizer = sizer
        let task = Task.detached(priority: .utility) { try urls.reduce(Int64(0)) { try $0 + sizer($1) } }
        return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }
}
