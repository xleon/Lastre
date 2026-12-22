import Foundation
import Testing
@testable import LastreCore

@Suite struct PackageCachesScannerTests {
    /// Answers `pgrep` and `brew cleanup --dry-run`; nothing else is ever run.
    final class FakeRunner: CommandRunning, @unchecked Sendable {
        private let lock = NSLock()
        private var _calls: [[String]] = []
        /// The `pgrep` patterns that match a process.
        var running: Set<String> = []
        var pgrepFails = false
        var dryRun = ""
        var dryRunStatus: Int32 = 0

        var calls: [[String]] { lock.withLock { _calls } }

        func run(_ executable: URL, _ arguments: [String], timeout: Duration) async throws -> CommandResult {
            lock.withLock { _calls.append([executable.path] + arguments) }
            if executable.path == "/usr/bin/pgrep" {
                if pgrepFails { return CommandResult(status: 3) }
                return CommandResult(status: running.contains(arguments.last ?? "") ? 0 : 1)
            }
            return CommandResult(status: dryRunStatus, stdout: dryRun)
        }
    }

    final class Looked: @unchecked Sendable {
        private let lock = NSLock()
        private var _commands: [ToolCommand] = []
        var commands: [ToolCommand] { lock.withLock { _commands } }
        func add(_ command: ToolCommand) { lock.withLock { _commands.append(command) } }
    }

    /// A fake home, with sizes that are just the folder's existence: each cache measures 100.
    struct Fixture {
        let base: URL
        let home: URL
        let runner = FakeRunner()
        let looked = Looked()

        static let folders = [".cache/uv", ".npm/_cacache", ".pub-cache", ".bun/install/cache", ".cargo/registry/src"]

        init(folders: [String] = Fixture.folders) throws {
            base = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
            home = base.appending(path: "home")
            try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
            for folder in folders { try make(folder) }
        }

        func make(_ path: String) throws {
            try FileManager.default.createDirectory(at: home.appending(path: path), withIntermediateDirectories: true)
        }

        func scanner(installed: Set<ToolCommand> = Set(ToolCommand.allCases), minItemBytes: Int64 = 50) -> PackageCachesScanner {
            PackageCachesScanner(
                home: home, runner: runner,
                locate: { [looked] command in
                    looked.add(command)
                    return installed.contains(command) ? URL(filePath: "/fake/bin/\(command.binary)") : nil
                },
                sizer: { FileManager.default.fileExists(atPath: $0.path) ? 100 : 0 },
                minItemBytes: minItemBytes)
        }

        func cleanup() { try? FileManager.default.removeItem(at: base) }
    }

    private func items(_ categories: [CleanupCategory]) -> [CleanupItem.ID: CleanupItem] {
        Dictionary(uniqueKeysWithValues: categories.flatMap(\.items).map { ($0.id, $0) })
    }

    @Test func listsOneSafeItemPerInstalledTool() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanup() }
        fixture.runner.dryRun = "==> This operation would free approximately 1.2GB of disk space.\n"
        let categories = try await fixture.scanner().scan()

        #expect(categories.map(\.id) == ["packages.safe"])
        #expect(categories[0].isSafe)
        let found = items(categories)
        #expect(Set(found.keys) == [
            "packages.uv", "packages.npm", "packages.homebrew", "packages.pub", "packages.bun", "packages.cargo",
        ])
        #expect(found["packages.uv"]?.actions == [.toolCommand(.uvCacheClean)])
        #expect(found["packages.uv"]?.detail == ["~/.cache/uv"])
        #expect(found["packages.homebrew"]?.bytes == 1_200_000_000)
        #expect(found["packages.homebrew"]?.name == .localized(key: "Homebrew old versions and downloads", count: nil))
        #expect(found["packages.cargo"]?.actions == [.emptyDirectory(fixture.home.appending(path: ".cargo/registry/src"))])
        #expect(found.values.allSatisfy { $0.lock == nil })
        #expect(fixture.runner.calls.contains([
            "/usr/bin/env", "PATH=/fake/bin:/usr/bin:/bin:/usr/sbin:/sbin", "HOMEBREW_NO_AUTOREMOVE=1",
            "HOMEBREW_NO_AUTO_UPDATE=1", "/fake/bin/brew", "cleanup", "--dry-run",
        ]))
    }

    @Test func aToolThatIsNotInstalledHasNoItemExceptCargo() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanup() }
        let categories = try await fixture.scanner(installed: []).scan()
        #expect(Set(items(categories).keys) == ["packages.cargo"])
    }

    @Test func underTheThresholdThereIsNoItemAndNoLookup() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanup() }
        fixture.runner.dryRun = "would free approximately 100B of disk space."
        let categories = try await fixture.scanner(minItemBytes: 101).scan()
        #expect(categories.isEmpty)
        // Homebrew is the exception: only `brew` knows its size.
        #expect(fixture.looked.commands == [.brewCleanup])
    }

    @Test func aSymlinkIsNeverListed() async throws {
        let fixture = try Fixture(folders: [])
        defer { fixture.cleanup() }
        try fixture.make("elsewhere")
        for folder in Fixture.folders {
            let link = fixture.home.appending(path: folder)
            try FileManager.default.createDirectory(at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: fixture.home.appending(path: "elsewhere"))
        }
        #expect(try await fixture.scanner().scan().isEmpty)
    }

    @Test(arguments: [
        ("==> This operation would free approximately 572.5MB of disk space.", Int64(572_500_000)),
        ("would free approximately 1.2GB of disk space.", Int64(1_200_000_000)),
        ("would free approximately 30KB of disk space.", Int64(30_000)),
    ])
    func readsTheDryRunFigure(output: String, bytes: Int64) {
        #expect(PackageCachesScanner.freedBytes(inDryRun: output) == bytes)
    }

    @Test func withoutAFigureOrWithAFailureThereIsNoHomebrewItem() async throws {
        let fixture = try Fixture(folders: [])
        defer { fixture.cleanup() }
        fixture.runner.dryRun = "Warning: nothing to do"
        #expect(try await fixture.scanner().scan().isEmpty)

        fixture.runner.dryRun = "would free approximately 1GB of disk space."
        fixture.runner.dryRunStatus = 1
        #expect(try await fixture.scanner().scan().isEmpty)
    }

    @Test func pubWithGlobalPackagesIsForReview() async throws {
        let fixture = try Fixture(folders: [".pub-cache/global_packages"])
        defer { fixture.cleanup() }
        // An empty folder is still safe.
        #expect(try await fixture.scanner().scan().map(\.id) == ["packages.safe"])

        try fixture.make(".pub-cache/global_packages/melos")
        let categories = try await fixture.scanner().scan()
        #expect(categories.map(\.id) == ["packages.review"])
        #expect(!categories[0].isSafe)
        #expect(categories[0].items.map(\.id) == ["packages.pub.global"])
    }

    @Test func globalPackagesActivatedAfterTheScanLockTheSafeItem() async throws {
        let fixture = try Fixture(folders: [".pub-cache"])
        defer { fixture.cleanup() }
        let scanner = fixture.scanner()
        let pub = try await scanner.scan().flatMap(\.items)
        #expect(await scanner.revalidate(pub).isEmpty)

        try fixture.make(".pub-cache/global_packages/melos")
        #expect(await scanner.revalidate(pub) == ["packages.pub": .inUse])
    }

    @Test func bunIsFreeWithoutLinksOrWithAnEmptyStore() async throws {
        let fixture = try Fixture(folders: [".bun/install/cache"])
        defer { fixture.cleanup() }
        #expect(try await fixture.scanner().scan().flatMap(\.items).map(\.lock) == [nil])

        try fixture.make(".bun/install/cache/links")
        #expect(try await fixture.scanner().scan().flatMap(\.items).map(\.lock) == [nil])
    }

    @Test func bunIsLockedWhileTheGlobalStoreHasPackages() async throws {
        let fixture = try Fixture(folders: [".bun/install/cache/links/react@18.3.1"])
        defer { fixture.cleanup() }
        #expect(try await fixture.scanner().scan().flatMap(\.items).map(\.lock) == [.inUse])
    }

    @Test func anUnreadableGlobalStoreLocksBun() async throws {
        let fixture = try Fixture(folders: [".bun/install/cache/links"])
        let links = fixture.home.appending(path: ".bun/install/cache/links")
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: links.path)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: links.path)
            fixture.cleanup()
        }
        #expect(try await fixture.scanner().scan().flatMap(\.items).map(\.lock) == [.inUse])
    }

    @Test func aGlobalStoreAppearingAfterTheScanLocksBun() async throws {
        let fixture = try Fixture(folders: [".bun/install/cache"])
        defer { fixture.cleanup() }
        let scanner = fixture.scanner()
        let found = try await scanner.scan().flatMap(\.items)
        #expect(await scanner.revalidate(found).isEmpty)

        try fixture.make(".bun/install/cache/links/react@18.3.1")
        #expect(await scanner.revalidate(found) == ["packages.bun": .inUse])
    }

    @Test(arguments: [
        ("uv|uvx", "packages.uv"), ("dart|dartvm|dartaotruntime", "packages.pub"), ("cargo", "packages.cargo"),
    ])
    func aRunningToolLocksItsItem(pattern: String, id: String) async throws {
        let fixture = try Fixture()
        defer { fixture.cleanup() }
        fixture.runner.running = [pattern]
        let scanner = fixture.scanner()
        let found = try await scanner.scan().flatMap(\.items)
        #expect(found.filter(\.isLocked).map(\.id) == [id])
        #expect(await scanner.revalidate(found) == [id: .inUse])
        #expect(fixture.runner.calls.contains(["/usr/bin/pgrep", "-x", pattern]))
    }

    @Test func aFailingProcessCheckCountsAsRunning() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanup() }
        fixture.runner.pgrepFails = true
        let found = try await fixture.scanner().scan().flatMap(\.items)
        #expect(Set(found.filter(\.isLocked).map(\.id)) == ["packages.uv", "packages.pub", "packages.cargo"])
    }

    @Test func aFolderTurnedIntoASymlinkAfterTheScanIsLocked() async throws {
        let fixture = try Fixture(folders: [".npm/_cacache", "elsewhere"])
        defer { fixture.cleanup() }
        let scanner = fixture.scanner()
        let found = try await scanner.scan().flatMap(\.items)
        let cache = fixture.home.appending(path: ".npm/_cacache")
        try FileManager.default.removeItem(at: cache)
        try FileManager.default.createSymbolicLink(at: cache, withDestinationURL: fixture.home.appending(path: "elsewhere"))
        #expect(await scanner.revalidate(found) == ["packages.npm": .inUse])
    }
}
