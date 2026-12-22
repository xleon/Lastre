import Foundation
import Testing
@testable import LastreCore

@Suite struct CleanupExecutorTests {
    final class RecordingRunner: CommandRunning, @unchecked Sendable {
        private let lock = NSLock()
        private var _calls: [[String]] = []
        var status: Int32 = 0

        var calls: [[String]] { lock.withLock { _calls } }

        func run(_ executable: URL, _ arguments: [String], timeout: Duration) async throws -> CommandResult {
            lock.withLock { _calls.append([executable.path] + arguments) }
            return CommandResult(status: status)
        }
    }

    struct FixedXcode: XcodeStatus {
        var running: Bool
        func isRunning() async -> Bool { running }
    }

    final class StubScanner: CleanupScanner, @unchecked Sendable {
        let id = "stub"
        var locks: [CleanupItem.ID: LockReason] = [:]
        private(set) var deleted: [CleanupItem.ID] = []
        func scan() async throws -> [CleanupCategory] { [] }
        func revalidate(_ items: [CleanupItem]) async -> [CleanupItem.ID: LockReason] { locks }
        func didDelete(_ itemID: CleanupItem.ID) async { deleted.append(itemID) }
    }

    struct Fixture {
        let base: URL
        let home: URL
        var derivedData: URL { home.appending(path: "Library/Developer/Xcode/DerivedData") }

        init() throws {
            base = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
            home = base.appending(path: "home")
            try FileManager.default.createDirectory(at: home.appending(path: "Library/Developer/Xcode/DerivedData"), withIntermediateDirectories: true)
        }

        func make(_ name: String) throws -> URL {
            let url = derivedData.appending(path: name)
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            try Data(count: 10).write(to: url.appending(path: "file"))
            return url
        }

        func executor(runner: RecordingRunner = RecordingRunner(), xcode: Bool = false) -> CleanupExecutor {
            CleanupExecutor(pathGuard: PathGuard(home: home, reposFolder: { [home] in home.appending(path: "Projects") }), runner: runner, xcode: FixedXcode(running: xcode))
        }
    }

    static func item(_ id: String, _ bytes: Int64, actions: [CleanupAction]) -> CleanupItem {
        CleanupItem(id: id, name: .verbatim(id), bytes: bytes, actions: actions)
    }

    private func toolExecutor(_ fixture: Fixture, runner: any CommandRunning, installed: Bool = true) -> CleanupExecutor {
        CleanupExecutor(
            pathGuard: PathGuard(home: fixture.home), runner: runner, xcode: FixedXcode(running: false),
            home: fixture.home,
            locate: { installed ? URL(filePath: "/fake/bin/\($0.binary)") : nil })
    }

    private func clean(_ command: ToolCommand, with executor: CleanupExecutor) async -> CleanupReport {
        let item = Self.item("tool", 100, actions: [.toolCommand(command)])
        return await executor.clean([CleanupCategory(id: "c", isSafe: true, items: [item])], using: StubScanner())
    }

    @Test func aToolCommandRunsThroughEnv() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.base) }
        let runner = RecordingRunner()
        let report = await clean(.uvCacheClean, with: toolExecutor(fixture, runner: runner))
        #expect(report.succeeded == ["tool"])
        let expected = ToolCommand.uvCacheClean.invocation(executable: URL(filePath: "/fake/bin/uv"), home: fixture.home)
        #expect(runner.calls == [["/usr/bin/env"] + expected])
    }

    @Test func aFailingToolCommandFailsTheItem() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.base) }
        let runner = RecordingRunner()
        runner.status = 1
        let report = await clean(.npmCacheClean, with: toolExecutor(fixture, runner: runner))
        #expect(report == CleanupReport(failed: ["tool"]))
    }

    @Test func withoutTheBinaryNothingRuns() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.base) }
        let runner = RecordingRunner()
        let report = await clean(.brewCleanup, with: toolExecutor(fixture, runner: runner, installed: false))
        #expect(report == CleanupReport(failed: ["tool"]))
        #expect(runner.calls.isEmpty)
    }

    /// Records whether the folder passed to `--cwd` had a `package.json` when the command ran.
    final class ProjectRunner: CommandRunning, @unchecked Sendable {
        private(set) var folder: String?
        private(set) var hadPackageJSON = false

        func run(_ executable: URL, _ arguments: [String], timeout: Duration) async throws -> CommandResult {
            if let flag = arguments.firstIndex(of: "--cwd") {
                folder = arguments[flag + 1]
                hadPackageJSON = FileManager.default.fileExists(atPath: arguments[flag + 1] + "/package.json")
            }
            return CommandResult(status: 0)
        }
    }

    @Test func bunRunsInATemporaryProjectThatIsRemovedAfterwards() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.base) }
        let runner = ProjectRunner()
        let report = await clean(.bunCacheRemove, with: toolExecutor(fixture, runner: runner))
        #expect(report.succeeded == ["tool"])
        #expect(runner.hadPackageJSON)
        let folder = try #require(runner.folder)
        #expect(!FileManager.default.fileExists(atPath: folder))
    }

    @Test func deletesAndSumsTheBytesOfWhatSucceeded() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.base) }
        let a = try fixture.make("a")
        let b = try fixture.make("b")
        let scanner = StubScanner()
        let category = CleanupCategory(id: "c", isSafe: true, items: [
            Self.item("a", 100, actions: [.removeDirectory(a)]), Self.item("b", 40, actions: [.removeDirectory(b)]),
        ])
        let report = await fixture.executor().clean([category], using: scanner)
        #expect(report == CleanupReport(freed: 140, succeeded: ["a", "b"]))
        #expect(!FileManager.default.fileExists(atPath: a.path))
        #expect(!FileManager.default.fileExists(atPath: b.path))
        #expect(scanner.deleted == ["a", "b"])
    }

    @Test func emptyDirectoryKeepsTheDirectory() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.base) }
        let dir = try fixture.make("ModuleCache.noindex")
        let category = CleanupCategory(id: "c", isSafe: true, items: [Self.item("m", 10, actions: [.emptyDirectory(dir)])])
        let report = await fixture.executor().clean([category], using: StubScanner())
        #expect(report.succeeded == ["m"])
        #expect(FileManager.default.fileExists(atPath: dir.path))
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path).isEmpty)
    }

    @Test func revalidationLocksSkipTheItemAndLeaveItOnDisk() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.base) }
        let a = try fixture.make("a")
        let b = try fixture.make("b")
        let scanner = StubScanner()
        scanner.locks = ["a": .booted]
        let category = CleanupCategory(id: "c", isSafe: true, items: [
            Self.item("a", 100, actions: [.removeDirectory(a)]), Self.item("b", 40, actions: [.removeDirectory(b)]),
        ])
        let report = await fixture.executor().clean([category], using: scanner)
        #expect(report == CleanupReport(freed: 40, succeeded: ["b"], skipped: ["a"]))
        #expect(FileManager.default.fileExists(atPath: a.path))
    }

    @Test func xcodeLocksSensitiveCategoriesOnly() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.base) }
        let a = try fixture.make("a")
        let b = try fixture.make("b")
        let sensitive = CleanupCategory(id: "s", isSafe: true, xcodeSensitive: true, items: [Self.item("a", 5, actions: [.removeDirectory(a)])])
        let plain = CleanupCategory(id: "p", isSafe: true, items: [Self.item("b", 7, actions: [.removeDirectory(b)])])
        let report = await fixture.executor(xcode: true).clean([sensitive, plain], using: StubScanner())
        #expect(report == CleanupReport(freed: 7, succeeded: ["b"], skipped: ["a"]))
    }

    @Test func itemsLockedInTheSnapshotAreNeverRun() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.base) }
        let a = try fixture.make("a")
        var item = Self.item("a", 5, actions: [.removeDirectory(a)])
        item.lock = .uncommittedChanges
        let report = await fixture.executor().clean([CleanupCategory(id: "c", isSafe: true, items: [item])], using: StubScanner())
        #expect(report.skipped == ["a"])
        #expect(FileManager.default.fileExists(atPath: a.path))
    }

    @Test func pathsOutsideTheAllowlistFailAndNothingIsDeleted() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.base) }
        let foreign = fixture.base.appending(path: "foreign")
        try FileManager.default.createDirectory(at: foreign, withIntermediateDirectories: true)
        let ok = try fixture.make("ok")
        // The second action is out of bounds: the first must not run either.
        let category = CleanupCategory(id: "c", isSafe: true, items: [
            Self.item("bad", 9, actions: [.removeDirectory(ok), .removeDirectory(foreign)]),
        ])
        let report = await fixture.executor().clean([category], using: StubScanner())
        #expect(report == CleanupReport(failed: ["bad"]))
        #expect(FileManager.default.fileExists(atPath: foreign.path))
        #expect(FileManager.default.fileExists(atPath: ok.path))
    }

    @Test func commandsRunSeriallyWithAbsoluteToolsAndNoForce() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.base) }
        let repo = fixture.home.appending(path: "Projects/repo")
        let worktree = repo.appending(path: ".claude/worktrees/w")
        try FileManager.default.createDirectory(at: repo, withIntermediateDirectories: true)
        let runner = RecordingRunner()
        let category = CleanupCategory(id: "c", isSafe: true, items: [
            Self.item("sim", 1, actions: [.simctl(["delete", "unavailable"])]),
            Self.item("wt", 1, actions: [.gitWorktreeRemove(repo: repo, path: worktree)]),
        ])
        let report = await fixture.executor(runner: runner).clean([category], using: StubScanner())
        #expect(report.succeeded == ["sim", "wt"])
        #expect(runner.calls == [
            ["/usr/bin/xcrun", "simctl", "delete", "unavailable"],
            ["/usr/bin/git", "-C", repo.path, "worktree", "remove", worktree.path],
        ])
    }

    @Test func aFailingCommandIsReportedAndDoesNotFreeBytes() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.base) }
        let runner = RecordingRunner()
        runner.status = 1
        let category = CleanupCategory(id: "c", isSafe: true, items: [Self.item("sim", 50, actions: [.simctl(["erase", "0F3A4B1C-6D7E-4F80-9A1B-2C3D4E5F6A7B"])])])
        let report = await fixture.executor(runner: runner).clean([category], using: StubScanner())
        #expect(report == CleanupReport(failed: ["sim"]))
    }

    @Test func reportsProgressAfterEveryItem() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.base) }
        let category = CleanupCategory(id: "c", isSafe: true, items: [
            Self.item("a", 1, actions: []), Self.item("b", 1, actions: []),
        ])
        let seen = Locked<[CleanupProgress]>([])
        _ = await fixture.executor().clean([category], using: StubScanner()) { progress in seen.withLock { $0.append(progress) } }
        #expect(seen.withLock { $0 } == [CleanupProgress(done: 0, total: 2), CleanupProgress(done: 1, total: 2), CleanupProgress(done: 2, total: 2)])
    }

    // MARK: Build folders

    private func buildFolder(_ path: String, in repo: URL, fixture: GitFixture) async throws -> URL {
        let folder = repo.appending(path: path)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try fixture.write("{}\n", to: "package.json", in: folder.deletingLastPathComponent())
        try fixture.write("node_modules/\n", to: ".gitignore", in: repo)
        try await fixture.git("add", "-A", in: repo)
        try await fixture.git("commit", "-q", "-m", "package", in: repo)
        try fixture.write("x\n", to: "dependency", in: folder)
        return folder
    }

    private func delete(_ folder: URL, of repo: URL, fixture: GitFixture) async -> CleanupReport {
        let executor = CleanupExecutor(
            pathGuard: PathGuard(home: fixture.home, reposFolder: { [root = fixture.root] in root }),
            runner: GitFixture.runner, xcode: FixedXcode(running: false))
        let item = Self.item("build", 1, actions: [.removeBuildFolder(repo: repo, path: folder)])
        return await executor.clean([CleanupCategory(id: "c", isSafe: true, items: [item])], using: StubScanner())
    }

    @Test func anIgnoredBuildFolderWithBracketsInItsPathIsDeleted() async throws {
        let fixture = try GitFixture()
        let repo = try await fixture.repository("app")
        let folder = try await buildFolder("app/[slug]/node_modules", in: repo, fixture: fixture)

        let report = await delete(folder, of: repo, fixture: fixture)

        #expect(report.succeeded == ["build"])
        #expect(!FileManager.default.fileExists(atPath: folder.path))
        #expect(FileManager.default.fileExists(atPath: folder.deletingLastPathComponent().path))
    }

    @Test func aBuildFolderGitNoLongerIgnoresStays() async throws {
        let fixture = try GitFixture()
        let repo = try await fixture.repository("app")
        let folder = try await buildFolder("node_modules", in: repo, fixture: fixture)
        try fixture.write("", to: ".gitignore", in: repo)

        let report = await delete(folder, of: repo, fixture: fixture)

        #expect(report.failed == ["build"])
        #expect(FileManager.default.fileExists(atPath: folder.path))
    }

    @Test func aBuildFolderWithATrackedFileStays() async throws {
        let fixture = try GitFixture()
        let repo = try await fixture.repository("app")
        let folder = try await buildFolder("node_modules", in: repo, fixture: fixture)
        try await fixture.git("add", "-f", "node_modules/dependency", in: repo)

        let report = await delete(folder, of: repo, fixture: fixture)

        #expect(report.failed == ["build"])
        #expect(FileManager.default.fileExists(atPath: folder.path))
    }

    @Test func aBuildFolderWithAFileTrackedUnderAnotherCaseStays() async throws {
        let fixture = try GitFixture()
        let repo = try await fixture.repository("app")
        let folder = try await buildFolder("app/[slug]/node_modules", in: repo, fixture: fixture)
        // The index has `Node_Modules`, the disk `node_modules`: the same folder on a case-insensitive disk.
        let blob = try await fixture.git("hash-object", "-w", "app/[slug]/node_modules/dependency", in: repo)
        try await fixture.git(
            "update-index", "--add", "--cacheinfo", "100644,\(blob),app/[slug]/Node_Modules/dependency", in: repo)

        let report = await delete(folder, of: repo, fixture: fixture)

        #expect(report.failed == ["build"])
        #expect(FileManager.default.fileExists(atPath: folder.appending(path: "dependency").path))
    }

    @Test func aBuildFolderThatIsAlreadyGoneCountsAsDeleted() async throws {
        let fixture = try GitFixture()
        let repo = try await fixture.repository("app")
        let folder = try await buildFolder("node_modules", in: repo, fixture: fixture)
        try FileManager.default.removeItem(at: folder)

        #expect(await delete(folder, of: repo, fixture: fixture).succeeded == ["build"])
    }
}

final class Locked<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value
    init(_ value: Value) { self.value = value }
    func withLock<R>(_ body: (inout Value) -> R) -> R { lock.withLock { body(&value) } }
}
