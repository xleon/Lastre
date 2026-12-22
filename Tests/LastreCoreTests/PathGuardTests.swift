import Foundation
import Testing
@testable import LastreCore

@Suite struct PathGuardTests {
    /// A setting that changes while the guard is alive.
    final class Folder: @unchecked Sendable {
        private let lock = NSLock()
        private var value: URL?
        init(_ url: URL?) { value = url }
        var url: URL? {
            get { lock.withLock { value } }
            set { lock.withLock { value = newValue } }
        }
    }

    /// A fake home with the allowlisted roots created, plus a foreign directory next to it.
    struct Sandbox {
        let base: URL
        let home: URL
        let outside: URL

        init() throws {
            base = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
            home = base.appending(path: "home")
            outside = base.appending(path: "outside")
            for path in ["Library/Developer/Xcode/DerivedData", "Library/Developer/CoreSimulator/Devices",
                         "Library/Caches/org.swift.swiftpm", "Projects/repo"] {
                try FileManager.default.createDirectory(at: home.appending(path: path), withIntermediateDirectories: true)
            }
            try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        }

        var derivedData: URL { home.appending(path: "Library/Developer/Xcode/DerivedData") }
        func cleanup() { try? FileManager.default.removeItem(at: base) }
    }

    @Test func ofCargoOnlyTheExtractedSourcesCanBeEmptied() throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanup() }
        let cargo = sandbox.home.appending(path: ".cargo")
        try FileManager.default.createDirectory(
            at: cargo.appending(path: "registry/src"), withIntermediateDirectories: true)
        let pathGuard = PathGuard(home: sandbox.home)

        try pathGuard.validate(.emptyDirectory(cargo.appending(path: "registry/src")))
        for path in ["", "registry", "registry/cache", "registry/index"] {
            #expect(throws: PathGuard.Violation.self) {
                try pathGuard.validate(.emptyDirectory(cargo.appending(path: path)))
            }
        }
    }

    @Test func removeAcceptsOnlyPathsStrictlyBelowARoot() throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanup() }
        let guardian = PathGuard(home: sandbox.home)
        try guardian.validate(.removeDirectory(sandbox.derivedData.appending(path: "App-abc")))
        #expect(throws: PathGuard.Violation.self) { try guardian.validate(.removeDirectory(sandbox.derivedData)) }
    }

    @Test func emptyAcceptsTheRootAndAnythingBelow() throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanup() }
        let guardian = PathGuard(home: sandbox.home)
        try guardian.validate(.emptyDirectory(sandbox.derivedData))
        try guardian.validate(.emptyDirectory(sandbox.derivedData.appending(path: "ModuleCache.noindex")))
    }

    @Test func dotDotCannotEscapeARoot() throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanup() }
        let guardian = PathGuard(home: sandbox.home)
        let escape = sandbox.derivedData.appending(path: "../../../../outside")
        #expect(throws: PathGuard.Violation.self) { try guardian.validate(.removeDirectory(escape)) }
        #expect(throws: PathGuard.Violation.self) { try guardian.validate(.emptyDirectory(escape)) }
    }

    @Test func aSymlinkPointingOutsideIsRejected() throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanup() }
        let link = sandbox.derivedData.appending(path: "link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: sandbox.outside)
        let guardian = PathGuard(home: sandbox.home)
        #expect(throws: PathGuard.Violation.self) { try guardian.validate(.removeDirectory(link)) }
        #expect(throws: PathGuard.Violation.self) {
            try guardian.validate(.emptyDirectory(link.appending(path: "child")))
        }
    }

    @Test func foreignPathsAreRejected() throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanup() }
        let guardian = PathGuard(home: sandbox.home)
        for url in [sandbox.outside, sandbox.home, sandbox.home.appending(path: "Documents"), URL(filePath: "/")] {
            #expect(throws: PathGuard.Violation.self) { try guardian.validate(.removeDirectory(url)) }
            #expect(throws: PathGuard.Violation.self) { try guardian.validate(.emptyDirectory(url)) }
        }
        // A sibling that merely shares the root's name as a prefix is not inside it.
        let sibling = sandbox.home.appending(path: "Library/Developer/Xcode/DerivedData-old/x")
        #expect(throws: PathGuard.Violation.self) { try guardian.validate(.removeDirectory(sibling)) }
    }

    @Test func simctlOnlyAllowsTheScriptsCommands() throws {
        let guardian = PathGuard(home: URL(filePath: "/nonexistent-home"))
        for arguments in [["delete", "unavailable"], ["erase", "0F3A4B1C-6D7E-4F80-9A1B-2C3D4E5F6A7B"], ["runtime", "delete", "0F3A4B1C-6D7E-4F80-9A1B-2C3D4E5F6A7B"],
                          ["--set", "previews", "delete", "all"]] {
            try guardian.validate(.simctl(arguments))
        }
        for arguments in [[], ["shutdown", "all"], ["delete"], ["erase", "a", "b"], ["runtime", "add", "x"],
                          ["--set", "/tmp", "delete", "all"],
                          ["erase", "booted"], ["erase", "all"], ["delete", "all"], ["delete", "booted"],
                          ["runtime", "delete", "all"], ["erase", "not-a-uuid"]] {
            #expect(throws: PathGuard.Violation.self) { try guardian.validate(.simctl(arguments)) }
        }
    }

    @Test func worktreesOnlyBelowTheReposFolder() throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanup() }
        let folder = sandbox.home.appending(path: "Projects")
        let guardian = PathGuard(home: sandbox.home, reposFolder: { folder })
        let repo = folder.appending(path: "repo")
        try guardian.validate(.gitWorktreeRemove(repo: repo, path: repo.appending(path: ".claude/worktrees/x")))
        #expect(throws: PathGuard.Violation.self) {
            try guardian.validate(.gitWorktreeRemove(repo: repo, path: repo))
        }
        #expect(throws: PathGuard.Violation.self) {
            try guardian.validate(.gitWorktreeRemove(repo: repo, path: sandbox.outside))
        }
        #expect(throws: PathGuard.Violation.self) {
            try guardian.validate(.gitWorktreeRemove(repo: sandbox.outside, path: repo.appending(path: "x")))
        }
        // The folder itself is not a repository.
        #expect(throws: PathGuard.Violation.self) {
            try guardian.validate(.gitWorktreeRemove(repo: folder, path: folder.appending(path: "x")))
        }
    }

    @Test func worktreesFollowTheFolderChosenInSettings() throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanup() }
        let current = Folder(sandbox.home.appending(path: "Projects"))
        let guardian = PathGuard(home: sandbox.home, reposFolder: { current.url })
        let repo = sandbox.home.appending(path: "Projects/repo")
        let other = sandbox.home.appending(path: "Code/app")
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        try guardian.validate(.gitWorktreeRemove(repo: repo, path: repo.appending(path: "wt")))
        #expect(throws: PathGuard.Violation.self) {
            try guardian.validate(.gitWorktreeRemove(repo: other, path: other.appending(path: "wt")))
        }
        // The folder changes between two validations: the old one stops working, the new one starts.
        current.url = sandbox.home.appending(path: "Code")
        try guardian.validate(.gitWorktreeRemove(repo: other, path: other.appending(path: "wt")))
        #expect(throws: PathGuard.Violation.self) {
            try guardian.validate(.gitWorktreeRemove(repo: repo, path: repo.appending(path: "wt")))
        }
    }

    @Test func worktreesAreRejectedWhileTheReposFolderIsUnset() throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanup() }
        let repo = sandbox.home.appending(path: "Projects/repo")
        let action = CleanupAction.gitWorktreeRemove(repo: repo, path: repo.appending(path: "wt"))
        // No folder, by default or explicitly: not even `~/Projects` is assumed.
        for guardian in [PathGuard(home: sandbox.home), PathGuard(home: sandbox.home, reposFolder: { nil })] {
            #expect(throws: PathGuard.Violation.reposFolderUnavailable) { try guardian.validate(action) }
        }
    }

    @Test func worktreesAreRejectedWhenTheReposFolderIsUnusable() throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanup() }
        let repo = sandbox.home.appending(path: "Projects/repo")
        let action = CleanupAction.gitWorktreeRemove(repo: repo, path: repo.appending(path: "wt"))
        // Missing, too broad (the home folder, `/`).
        for folder in [sandbox.base.appending(path: "gone"), sandbox.home, URL(filePath: "/")] {
            let guardian = PathGuard(home: sandbox.home, reposFolder: { folder })
            #expect(throws: PathGuard.Violation.reposFolderUnavailable) { try guardian.validate(action) }
        }
    }

    @Test func buildFoldersOnlyInRepositoriesOfTheReposFolder() throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanup() }
        let fileManager = FileManager.default
        let folder = sandbox.home.appending(path: "Projects")
        let repo = folder.appending(path: "repo")
        func make(_ path: String, in parent: URL = repo) throws -> URL {
            let url = parent.appending(path: path)
            try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
            return url
        }
        func manifest(_ path: String, in parent: URL = repo) throws {
            try Data().write(to: parent.appending(path: path))
        }
        _ = try make(".git")
        try manifest("Cargo.toml")
        let target = try make("target")
        let guardian = PathGuard(home: sandbox.home, reposFolder: { folder })
        try guardian.validate(.removeBuildFolder(repo: repo, path: target))

        func rejects(_ path: URL, of repository: URL = repo, sourceLocation: SourceLocation = #_sourceLocation) {
            #expect(throws: PathGuard.Violation.self, sourceLocation: sourceLocation) {
                try guardian.validate(.removeBuildFolder(repo: repository, path: path))
            }
        }
        for unset in [PathGuard(home: sandbox.home), PathGuard(home: sandbox.home, reposFolder: { sandbox.home })] {
            #expect(throws: PathGuard.Violation.reposFolderUnavailable) {
                try unset.validate(.removeBuildFolder(repo: repo, path: target))
            }
        }
        rejects(repo)
        rejects(repo.appending(path: "target/../../repo"))
        rejects(sandbox.outside.appending(path: "target"), of: sandbox.outside)
        // A symlink to the outside, and one to another build folder.
        try manifest("Cargo.toml", in: sandbox.outside)
        let outsideTarget = try make("target", in: sandbox.outside)
        let linked = try make("linked")
        try manifest("Cargo.toml", in: linked)
        try fileManager.createSymbolicLink(at: linked.appending(path: "target"), withDestinationURL: outsideTarget)
        rejects(linked.appending(path: "target"))
        try fileManager.removeItem(at: linked.appending(path: "target"))
        try fileManager.createSymbolicLink(at: linked.appending(path: "target"), withDestinationURL: target)
        rejects(linked.appending(path: "target"))
        // Name not on the list, and no manifest next to it.
        rejects(try make("dist"))
        rejects(try make("node_modules"))
        // Inside `.git`.
        try manifest("Cargo.toml", in: try make(".git/modules"))
        rejects(try make(".git/modules/target"))
        // A nested repository or worktree, around the folder or checked out inside it.
        let nested = try make("nested")
        try manifest("Cargo.toml", in: nested)
        let nestedTarget = try make("target", in: nested)
        try guardian.validate(.removeBuildFolder(repo: repo, path: nestedTarget))
        try manifest(".git", in: nested)
        rejects(nestedTarget)
        try manifest("pubspec.yaml")
        let build = try make("build")
        let web = try make("web", in: build)
        try manifest(".git", in: web)
        rejects(build)
    }
}
