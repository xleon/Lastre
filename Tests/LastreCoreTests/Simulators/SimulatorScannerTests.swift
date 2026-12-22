import Foundation
import Testing
@testable import LastreCore

@Suite struct SimulatorScannerTests {
    /// Answers `xcrun simctl …` from a table and records what it was asked.
    final class FakeSimctl: CommandRunning, @unchecked Sendable {
        private let lock = NSLock()
        private var _calls: [[String]] = []
        var devices = CommandResult(status: 0, stdout: #"{"devices": {}}"#)
        var runtimes = CommandResult(status: 0, stdout: "{}")
        var launchError: CommandError?

        var calls: [[String]] { lock.withLock { _calls } }

        func run(_ executable: URL, _ arguments: [String], timeout: Duration) async throws -> CommandResult {
            lock.withLock { _calls.append(arguments) }
            if let launchError { throw launchError }
            if arguments == ["simctl", "list", "devices", "-j"] { return devices }
            if arguments == ["simctl", "runtime", "list", "-j"] { return runtimes }
            return CommandResult(status: 1)
        }
    }

    struct Tree {
        let home: URL
        var devices: URL { home.appending(path: "Library/Developer/CoreSimulator/Devices") }
        var previews: URL { home.appending(path: "Library/Developer/Xcode/UserData/Previews") }

        init() throws {
            home = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
            try FileManager.default.createDirectory(at: devices, withIntermediateDirectories: true)
        }

        func remove() { try? FileManager.default.removeItem(at: home) }

        /// Files of the given sizes (bytes) in the places the scanner looks at.
        func device(_ udid: String, dead: Int = 0, logs: Int = 0, rest: Int = 0) throws {
            let root = devices.appending(path: udid)
            try fill(root.appending(path: "data/Library/Caches/com.apple.containermanagerd/Dead"), dead)
            try fill(root.appending(path: "data/var/db/diagnostics"), logs / 2)
            try fill(root.appending(path: "data/var/db/uuidtext"), logs - logs / 2)
            try fill(root.appending(path: "data/Containers"), rest)
        }

        func fill(_ folder: URL, _ bytes: Int) throws {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if bytes > 0 { try Data(repeating: 1, count: bytes).write(to: folder.appending(path: "blob")) }
        }
    }

    /// Actions as text, so a folder compares equal with or without a trailing slash.
    static func text(_ actions: [CleanupAction]) -> [String] {
        actions.map {
            switch $0 {
            case let .emptyDirectory(url): "empty " + url.path
            case let .removeDirectory(url): "remove " + url.path
            case let .simctl(arguments): "simctl " + arguments.joined(separator: " ")
            case let .gitWorktreeRemove(repo, path): "worktree \(repo.path) \(path.path)"
            case let .removeBuildFolder(repo, path): "build \(repo.path) \(path.path)"
            case let .toolCommand(command): command.rawValue
            }
        }
    }

    static let ios26 = "com.apple.CoreSimulator.SimRuntime.iOS-26-0"
    static let big = 200_000
    static let small = 4_000

    /// Thresholds in KB instead of MB and GB, so the temporary trees stay small.
    func scanner(_ tree: Tree, _ runner: FakeSimctl) -> SimulatorScanner {
        SimulatorScanner(home: tree.home, runner: runner, minItemBytes: 100_000, eraseMinBytes: 400_000)
    }

    static func listing(_ devices: [(udid: String, name: String, state: String, available: Bool)]) -> CommandResult {
        let entries = devices.map {
            #"{"udid": "\#($0.udid)", "name": "\#($0.name)", "state": "\#($0.state)", "isAvailable": \#($0.available)}"#
        }
        return CommandResult(status: 0, stdout: #"{"devices": {"\#(ios26)": [\#(entries.joined(separator: ","))]}}"#)
    }

    @Test func offersDeadDataLogsAndEraseOfAShutdownSimulator() async throws {
        let tree = try Tree()
        defer { tree.remove() }
        let udid = UUID().uuidString
        try tree.device(udid, dead: Self.big, logs: Self.big, rest: 500_000)
        let runner = FakeSimctl()
        runner.devices = Self.listing([(udid, "iPhone 17", "Shutdown", true)])

        let categories = try await scanner(tree, runner).scan()

        #expect(categories.map(\.id) == ["dead", "logs", "erase"])
        let dead = try #require(categories[0].items.first)
        #expect(dead.id == "sim.dead.\(udid)")
        #expect(dead.name == .verbatim("iPhone 17"))
        #expect(dead.detail == ["iOS 26.0"])
        #expect(dead.bytes >= Int64(Self.big) && dead.lock == nil)
        #expect(Self.text(dead.actions) == ["empty " + tree.devices.path + "/\(udid)/data/Library/Caches/com.apple.containermanagerd/Dead"])
        let logs = try #require(categories[1].items.first)
        #expect(Self.text(logs.actions) == [
            "empty " + tree.devices.path + "/\(udid)/data/var/db/diagnostics",
            "empty " + tree.devices.path + "/\(udid)/data/var/db/uuidtext",
        ])
        let erase = try #require(categories[2].items.first)
        #expect(erase.actions == [.simctl(["erase", udid])])
        // What the erase would free is what is left after the dead data and the logs.
        #expect(erase.bytes >= 500_000 && erase.bytes < 500_000 + Int64(Self.small))
        #expect(categories.map(\.isSafe) == [true, true, false])
    }

    @Test func skipsWhatIsBelowTheThresholds() async throws {
        let tree = try Tree()
        defer { tree.remove() }
        let udid = UUID().uuidString
        try tree.device(udid, dead: Self.small, logs: Self.small, rest: 300_000)
        let runner = FakeSimctl()
        runner.devices = Self.listing([(udid, "iPhone 17", "Shutdown", true)])
        #expect(try await scanner(tree, runner).scan().isEmpty)
    }

    @Test func aBootedSimulatorComesOutLocked() async throws {
        let tree = try Tree()
        defer { tree.remove() }
        let udid = UUID().uuidString
        try tree.device(udid, dead: Self.big, logs: Self.big, rest: 500_000)
        let runner = FakeSimctl()
        runner.devices = Self.listing([(udid, "iPhone 17", "Booted", true)])

        let categories = try await scanner(tree, runner).scan()

        let items = categories.flatMap(\.items)
        #expect(items.count == 3)
        #expect(items.allSatisfy { $0.lock == .booted })
        #expect(categories.reclaimableBytes == 0)
        #expect(categories.flatMap(\.defaultSelection).isEmpty)
    }

    @Test func groupsSimulatorsWithoutARuntimeIntoOneItem() async throws {
        let tree = try Tree()
        defer { tree.remove() }
        let a = UUID().uuidString, b = UUID().uuidString, missing = UUID().uuidString
        try tree.device(a, dead: Self.big, rest: Self.big)
        try tree.device(b, rest: Self.big)
        let runner = FakeSimctl()
        runner.devices = Self.listing([
            (a, "Old", "Shutdown", false), (b, "Older", "Shutdown", false), (missing, "No folder", "Shutdown", false),
        ])

        let categories = try await scanner(tree, runner).scan()

        #expect(categories.map(\.id) == ["unavailable"])
        let item = try #require(categories.first?.items.first)
        #expect(item.name == .localized(key: "%lld simulators", count: 2))
        #expect(item.actions == [.simctl(["delete", "unavailable"])])
        #expect(item.bytes >= Int64(Self.big * 3))
        #expect(categories.first?.isSafe == true)
    }

    @Test func offersThePreviewSimulatorsWhenTheyAreBigEnough() async throws {
        let tree = try Tree()
        defer { tree.remove() }
        try tree.fill(tree.previews.appending(path: "Devices/X"), Self.big)
        let categories = try await scanner(tree, FakeSimctl()).scan()

        #expect(categories.map(\.id) == ["previews"])
        #expect(categories.first?.xcodeSensitive == true && categories.first?.isSafe == true)
        let item = try #require(categories.first?.items.first)
        #expect(Self.text(item.actions) == ["simctl --set previews delete all", "empty " + tree.previews.path])
    }

    @Test func offersSupersededRuntimesFromTheRealList() async throws {
        let tree = try Tree()
        defer { tree.remove() }
        let runner = FakeSimctl()
        runner.runtimes = CommandResult(status: 0, stdout: SimctlFixtures.runtimes)

        let categories = try await scanner(tree, runner).scan()

        #expect(categories.map(\.id) == ["runtimes"])
        #expect(categories.first?.isSafe == false)
        let items = try #require(categories.first?.items)
        #expect(items.count == 2)
        let base = try #require(items.first { $0.id == "sim.runtime.048B5275-3F4F-4EE9-9727-DA9B18D6AA54" })
        #expect(base.name == .verbatim("iOS 27.2"))
        #expect(base.bytes == 8_315_434_484)
        #expect(base.detail == ["→ iOS 27.3"])
        #expect(base.actions == [.simctl(["runtime", "delete", "048B5275-3F4F-4EE9-9727-DA9B18D6AA54"]), .simctl(["delete", "unavailable"])])
        let perDevice = try #require(items.first { $0.id == "sim.runtime.B1F17BAD-CE72-4AED-BE1A-3422079CAE23" })
        #expect(perDevice.detail == ["iPhone19-4", "→ iOS 27.3"])
    }

    @Test func aBootedSimulatorKeepsItsRuntimeOutOfTheList() async throws {
        let tree = try Tree()
        defer { tree.remove() }
        let runner = FakeSimctl()
        runner.runtimes = CommandResult(status: 0, stdout: SimctlFixtures.runtimes)
        let udid = UUID().uuidString
        runner.devices = CommandResult(status: 0, stdout: """
        {"devices": {"com.apple.CoreSimulator.SimRuntime.iOS-27-2-iPhone19-4": [
          {"udid": "\(udid)", "name": "Duo", "state": "Booted", "isAvailable": true}]}}
        """)
        // The device runs the per-device runtime, which builds on the base one: neither is offered.
        #expect(try await scanner(tree, runner).scan().isEmpty)
    }

    @Test func aRuntimeListThatFailsStillLeavesTheRest() async throws {
        let tree = try Tree()
        defer { tree.remove() }
        try tree.fill(tree.previews, Self.big)
        let runner = FakeSimctl()
        runner.runtimes = CommandResult(status: 1, stderr: "unknown subcommand")
        #expect(try await scanner(tree, runner).scan().map(\.id) == ["previews"])
    }

    @Test func withoutFullXcodeTheScanReportsTheMissingTool() async throws {
        let tree = try Tree()
        defer { tree.remove() }
        let runner = FakeSimctl()
        runner.devices = CommandResult(status: 72, stderr: "xcrun: error: unable to find utility \"simctl\"")
        await #expect(throws: CleanupScanError.toolMissing("simctl")) { try await scanner(tree, runner).scan() }

        runner.launchError = .launchFailed("no such file")
        await #expect(throws: CleanupScanError.toolMissing("xcrun")) { try await scanner(tree, runner).scan() }
    }

    @Test func otherSimctlFailuresAreScanFailures() async throws {
        let tree = try Tree()
        defer { tree.remove() }
        let runner = FakeSimctl()
        runner.devices = CommandResult(status: 1)
        await #expect(throws: CleanupScanError.failed("simctl exited with status 1")) { try await scanner(tree, runner).scan() }
    }

    // MARK: Revalidation

    private func item(_ id: String) -> CleanupItem {
        CleanupItem(id: id, name: .verbatim(id), bytes: 1, actions: [])
    }

    @Test func revalidationLocksASimulatorThatBootedSinceTheScan() async throws {
        let tree = try Tree()
        defer { tree.remove() }
        let runner = FakeSimctl()
        runner.devices = Self.listing([("A", "One", "Booted", true), ("B", "Two", "Shutdown", true)])
        let items = ["sim.dead.A", "sim.logs.A", "sim.erase.A", "sim.dead.B", "sim.unavailable", "sim.previews"].map(item)

        let locks = await scanner(tree, runner).revalidate(items)

        #expect(locks == ["sim.dead.A": .booted, "sim.logs.A": .booted, "sim.erase.A": .booted])
        // One `simctl list` for the whole call.
        #expect(runner.calls == [["simctl", "list", "devices", "-j"]])
    }

    @Test func revalidationLocksARuntimeABootedSimulatorUsesNow() async throws {
        let tree = try Tree()
        defer { tree.remove() }
        let runner = FakeSimctl()
        runner.devices = CommandResult(status: 0, stdout: """
        {"devices": {"com.apple.CoreSimulator.SimRuntime.iOS-27-2": [
          {"udid": "A", "name": "One", "state": "Booted", "isAvailable": true}]}}
        """)
        runner.runtimes = CommandResult(status: 0, stdout: SimctlFixtures.runtimes)
        let items = ["sim.runtime.048B5275-3F4F-4EE9-9727-DA9B18D6AA54", "sim.runtime.D4CE826B-A502-4CC5-8FF9-31B7B9B579E3"].map(item)

        let locks = await scanner(tree, runner).revalidate(items)

        #expect(locks == ["sim.runtime.048B5275-3F4F-4EE9-9727-DA9B18D6AA54": .booted])
    }

    @Test func revalidationLocksEverythingItCannotCheck() async throws {
        let tree = try Tree()
        defer { tree.remove() }
        let runner = FakeSimctl()
        runner.devices = CommandResult(status: 72)
        let locks = await scanner(tree, runner).revalidate(["sim.dead.A", "sim.runtime.X", "sim.previews"].map(item))
        #expect(locks == ["sim.dead.A": .inUse, "sim.runtime.X": .inUse])
    }

    @Test func revalidationOfOtherItemsDoesNotRunSimctl() async throws {
        let tree = try Tree()
        defer { tree.remove() }
        let runner = FakeSimctl()
        let locks = await scanner(tree, runner).revalidate(["sim.previews", "sim.unavailable"].map(item))
        #expect(locks.isEmpty && runner.calls.isEmpty)
    }

    // MARK: Safety net

    @Test func everyActionTheScannerBuildsPassesThePathGuard() async throws {
        let tree = try Tree()
        defer { tree.remove() }
        let udid = UUID().uuidString
        try tree.device(udid, dead: Self.big, logs: Self.big, rest: 500_000)
        try tree.fill(tree.previews, Self.big)
        let runner = FakeSimctl()
        runner.devices = Self.listing([(udid, "iPhone 17", "Shutdown", true), (UUID().uuidString, "Old", "Shutdown", false)])
        runner.runtimes = CommandResult(status: 0, stdout: SimctlFixtures.runtimes)

        let categories = try await scanner(tree, runner).scan()

        let guardrail = PathGuard(home: tree.home)
        let actions = categories.flatMap(\.items).flatMap(\.actions)
        #expect(!actions.isEmpty)
        for action in actions { try guardrail.validate(action) }
    }
}
