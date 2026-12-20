import Foundation
import Testing
@testable import LastreCore

@Suite struct PathGuardTests {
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

    @Test func worktreesOnlyBelowProjects() throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanup() }
        let guardian = PathGuard(home: sandbox.home)
        let repo = sandbox.home.appending(path: "Projects/repo")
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
    }
}
