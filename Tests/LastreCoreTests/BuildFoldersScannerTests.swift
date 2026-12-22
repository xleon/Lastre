import Foundation
import Testing
@testable import LastreCore

@Suite struct BuildFoldersScannerTests {
    static let stale = BuildFoldersScanner.staleCategory
    static let recent = BuildFoldersScanner.recentCategory

    /// A process list that can change while the scanner is alive.
    final class Processes: @unchecked Sendable {
        private let lock = NSLock()
        private var value = [Processes.unrelated]

        static let unrelated = RunningProcess(executable: URL(filePath: "/usr/bin/true"), workingDirectory: URL(filePath: "/"))

        var list: [RunningProcess] {
            get { lock.withLock { value } }
            set { lock.withLock { value = newValue } }
        }
    }

    struct Fixture {
        let git: GitFixture
        let processes = Processes()

        init() throws { git = try GitFixture() }

        var scanner: BuildFoldersScanner {
            BuildFoldersScanner(
                root: { [root = git.root] in root }, runner: GitFixture.runner, home: git.home,
                processes: { [processes] in processes.list }, minItemBytes: 50_000)
        }

        /// A repository that ignores every build folder name and tracks the given manifests.
        func repository(_ name: String, manifests: [String]) async throws -> URL {
            let repo = try await git.repository(name)
            try git.write("target/\n.build/\nbuild/\n.dart_tool/\nnode_modules/\ndist/\n", to: ".gitignore", in: repo)
            for manifest in manifests {
                try FileManager.default.createDirectory(
                    at: repo.appending(path: manifest).deletingLastPathComponent(), withIntermediateDirectories: true)
                try git.write("x\n", to: manifest, in: repo)
            }
            try await git.git("add", "-A", in: repo)
            try await git.git("commit", "-q", "-m", "manifests", in: repo)
            return repo
        }

        @discardableResult
        func build(_ path: String, in repo: URL, bytes: Int = 100_000) throws -> URL {
            let folder = repo.appending(path: path)
            let inner = folder.appending(path: "debug")
            try FileManager.default.createDirectory(at: inner, withIntermediateDirectories: true)
            try Data(repeating: 1, count: bytes).write(to: inner.appending(path: "binary"))
            return folder
        }

        /// Makes the folder and the repository's activity look `days` old.
        func age(_ folder: URL, of repo: URL, days: Double) throws {
            let date = Date(timeIntervalSinceNow: -days * 24 * 60 * 60)
            let inside = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
            for url in inside + [folder, repo.appending(path: ".git/logs/HEAD")] {
                try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: url.path)
            }
        }
    }

    // MARK: What is listed

    @Test func listsIgnoredFoldersNextToTheirManifest() async throws {
        let fixture = try Fixture()
        let repo = try await fixture.repository("app", manifests: ["Cargo.toml", "Package.swift", "pubspec.yaml", "web/package.json"])
        for path in ["target", ".build", "build", ".dart_tool", "web/node_modules"] { try fixture.build(path, in: repo) }

        let items = try await fixture.scanner.scan().flatMap(\.items)

        let details = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.detail) })
        #expect(details == [
            .verbatim("app/target"): ["Rust"],
            .verbatim("app/.build"): ["SwiftPM"],
            .verbatim("app/build"): ["Flutter"],
            .verbatim("app/.dart_tool"): ["Flutter"],
            .verbatim("app/web/node_modules"): ["Node"],
        ])
        #expect(items.allSatisfy { $0.lock == nil && $0.date != nil && $0.bytes >= 100_000 })
    }

    @Test func leavesOutWhatIsNotABuildFolder() async throws {
        let fixture = try Fixture()
        let repo = try await fixture.repository("app", manifests: ["Cargo.toml", "small/Cargo.toml", "tracked/Cargo.toml", "link/Cargo.toml"])
        // No manifest, not on the list, under the minimum size.
        try fixture.build("build", in: repo)
        try fixture.build("dist", in: repo)
        try fixture.build("small/target", in: repo, bytes: 10)
        // Holds a tracked file.
        try fixture.build("tracked/target", in: repo)
        try await fixture.git.git("add", "-f", "tracked/target/debug/binary", in: repo)
        // A symlink.
        let real = try fixture.build("elsewhere", in: fixture.git.outside)
        try FileManager.default.createSymbolicLink(at: repo.appending(path: "link/target"), withDestinationURL: real)

        #expect(try await fixture.scanner.scan() == [])
    }

    @Test func aFolderWithOnlyItsContentsIgnoredIsNotListed() async throws {
        let fixture = try Fixture()
        let repo = try await fixture.repository("app", manifests: ["Cargo.toml"])
        try fixture.git.write("target/*\n", to: ".gitignore", in: repo)
        try fixture.build("target", in: repo)
        // What makes it a candidate at all: git reports the folder as ignored in the listing.
        let listed = try await fixture.git.git("ls-files", "-o", "-i", "--exclude-standard", "--directory", in: repo)
        #expect(listed.split(separator: "\n").contains("target/"))

        #expect(try await fixture.scanner.scan() == [])
    }

    @Test func onlyTheOuterFolderOfNestedOnesIsListed() async throws {
        let fixture = try Fixture()
        let repo = try await fixture.repository("app", manifests: ["package.json"])
        try fixture.build("node_modules/dependency/node_modules", in: repo)
        try fixture.git.write("{}\n", to: "package.json", in: repo.appending(path: "node_modules/dependency"))

        let names = try await fixture.scanner.scan().flatMap(\.items).map(\.name)

        #expect(names == [.verbatim("app/node_modules")])
    }

    @Test func linkedWorktreesAreLeftOut() async throws {
        let fixture = try Fixture()
        let repo = try await fixture.repository("app", manifests: ["Cargo.toml"])
        let worktree = try await fixture.git.worktree("wt", branch: "wt", of: repo)
        try fixture.build("target", in: worktree)

        #expect(try await fixture.scanner.scan() == [])
    }

    @Test func nothingWithoutAUsableFolder() async throws {
        let fixture = try Fixture()
        let repo = try await fixture.repository("app", manifests: ["Cargo.toml"])
        try fixture.build("target", in: repo)
        for folder in [nil, fixture.git.home, fixture.git.base.appending(path: "gone")] {
            let runner = RecordingRunner()
            let scanner = BuildFoldersScanner(root: { folder }, runner: runner, home: fixture.git.home, processes: { [] })
            #expect(try await scanner.scan() == [])
            #expect(runner.calls == 0)
        }
    }

    // MARK: Last use

    @Test func foldersUnusedForTwoWeeksAreStale() async throws {
        let fixture = try Fixture()
        let old = try await fixture.repository("old", manifests: ["Cargo.toml"])
        try fixture.age(try fixture.build("target", in: old), of: old, days: 15)
        let fresh = try await fixture.repository("fresh", manifests: ["Cargo.toml"])
        try fixture.age(try fixture.build("target", in: fresh), of: fresh, days: 13)

        let categories = try await fixture.scanner.scan()

        #expect(categories.map(\.id) == [Self.stale, Self.recent])
        #expect(categories.category(of: "old/target") == Self.stale)
        #expect(categories.category(of: "fresh/target") == Self.recent)
        #expect(categories.map(\.isSafe) == [true, false])
    }

    @Test func recentActivityInTheRepositoryCountsAsUse() async throws {
        let fixture = try Fixture()
        let repo = try await fixture.repository("app", manifests: ["package.json"])
        try fixture.age(try fixture.build("node_modules", in: repo), of: repo, days: 40)
        try FileManager.default.setAttributes(
            [.modificationDate: Date()], ofItemAtPath: repo.appending(path: ".git/logs/HEAD").path)

        let categories = try await fixture.scanner.scan()

        #expect(categories.category(of: "app/node_modules") == Self.recent)
    }

    @Test func aFolderRebuiltAfterTheScanIsLockedAndChangesItsId() async throws {
        let fixture = try Fixture()
        let repo = try await fixture.repository("app", manifests: ["Cargo.toml"])
        let target = try fixture.build("target", in: repo)
        try fixture.age(target, of: repo, days: 30)
        let scanner = fixture.scanner
        let item = try #require(try await scanner.scan().item(named: "app/target"))
        #expect(await scanner.revalidate([item]) == [:])

        try Data([1]).write(to: target.appending(path: "debug/new"))

        #expect(await scanner.revalidate([item]) == [item.id: .inUse])
        let rebuilt = try #require(try await scanner.scan().item(named: "app/target"))
        #expect(rebuilt.id != item.id)
    }

    // MARK: Processes

    private func lock(of name: String, with processes: [RunningProcess], in fixture: Fixture) async throws -> LockReason? {
        fixture.processes.list = processes
        return try #require(try await fixture.scanner.scan().item(named: name)).lock
    }

    private func process(_ executable: URL, in directory: URL? = nil) -> RunningProcess {
        RunningProcess(executable: executable, workingDirectory: directory)
    }

    @Test func aProgramRunningFromInsideLocksTheFolder() async throws {
        let fixture = try Fixture()
        let repo = try await fixture.repository("app", manifests: ["Cargo.toml"])
        let target = try fixture.build("target", in: repo)
        let link = fixture.git.outside.appending(path: "link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: repo)

        #expect(try await lock(of: "app/target", with: [process(target.appending(path: "debug/binary"))], in: fixture) == .inUse)
        #expect(try await lock(of: "app/target", with: [process(link.appending(path: "target/debug/binary"))], in: fixture) == .inUse)
        #expect(try await lock(of: "app/target", with: [process(repo.appending(path: "target2/daemon"))], in: fixture) == nil)
        // An empty list means the processes couldn't be read.
        #expect(try await lock(of: "app/target", with: [], in: fixture) == .inUse)
    }

    @Test func aScriptRuntimeWorkingInTheProjectLocksNodeModules() async throws {
        let fixture = try Fixture()
        let repo = try await fixture.repository("app", manifests: ["web/package.json", "Cargo.toml"])
        try fixture.build("web/node_modules", in: repo)
        try fixture.build("target", in: repo)
        let other = try await fixture.repository("other", manifests: ["file.txt"])
        let web = repo.appending(path: "web")
        let name = "app/web/node_modules"

        for runtime in ["node", "bun", "deno"] {
            let running = process(URL(filePath: "/opt/bin/\(runtime)"), in: web)
            #expect(try await lock(of: name, with: [running], in: fixture) == .inUse)
        }
        let node = URL(filePath: "/opt/bin/node")
        #expect(try await lock(of: name, with: [process(node, in: web.appending(path: "src"))], in: fixture) == .inUse)
        #expect(try await lock(of: name, with: [process(node, in: other)], in: fixture) == nil)
        #expect(try await lock(of: name, with: [process(URL(filePath: "/bin/zsh"), in: web)], in: fixture) == nil)
        #expect(try await lock(of: "app/target", with: [process(node, in: repo)], in: fixture) == nil)
    }

    @Test func aProcessThatAppearsAfterTheScanLocksInRevalidate() async throws {
        let fixture = try Fixture()
        let repo = try await fixture.repository("app", manifests: ["Cargo.toml"])
        let target = try fixture.build("target", in: repo)
        let scanner = fixture.scanner
        let item = try #require(try await scanner.scan().item(named: "app/target"))
        #expect(await scanner.revalidate([item]) == [:])

        fixture.processes.list = [process(target.appending(path: "debug/binary"))]

        #expect(await scanner.revalidate([item]) == [item.id: .inUse])
    }
}
