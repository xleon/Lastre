import Foundation
import Testing
@testable import LastreCore

/// The whole path of a deletion on real repositories: scan, executor, revalidation, `PathGuard`, `git worktree remove`.
@Suite struct WorktreeDeletionTests {
    struct NoXcode: XcodeStatus {
        func isRunning() async -> Bool { false }
    }

    func executor(_ fixture: GitFixture, folder: URL?) -> CleanupExecutor {
        CleanupExecutor(
            pathGuard: PathGuard(home: fixture.home, reposFolder: { folder }), runner: GitFixture.runner,
            xcode: NoXcode())
    }

    @Test func aMergedCleanWorktreeIsRemovedAndItsBranchIsKept() async throws {
        let fixture = try GitFixture()
        let repo = try await fixture.repository("app")
        let worktree = try await fixture.worktree("done", branch: "done", of: repo)
        let scanner = fixture.scanner()
        let categories = try await scanner.scan()

        let report = await executor(fixture, folder: fixture.root).clean(categories, using: scanner)
        #expect(report.succeeded.count == 1 && report.failed.isEmpty && report.skipped.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: worktree.path))
        #expect(try await fixture.git("branch", "--list", "done", in: repo).contains("done"))
    }

    @Test func aWorktreeThatGotChangesAfterTheScanIsSkippedAndSurvives() async throws {
        let fixture = try GitFixture()
        let repo = try await fixture.repository("app")
        let worktree = try await fixture.worktree("busy", branch: "busy", of: repo)
        let scanner = fixture.scanner()
        let categories = try await scanner.scan()
        try fixture.write("unsaved work\n", to: "file", in: worktree)

        let report = await executor(fixture, folder: fixture.root).clean(categories, using: scanner)
        #expect(report.skipped.count == 1 && report.succeeded.isEmpty)
        #expect(try String(contentsOf: worktree.appending(path: "file"), encoding: .utf8) == "unsaved work\n")
    }

    @Test func nothingIsRemovedWhileTheReposFolderIsUnset() async throws {
        let fixture = try GitFixture()
        let repo = try await fixture.repository("app")
        let worktree = try await fixture.worktree("kept", branch: "kept", of: repo)
        let scanner = fixture.scanner()
        let categories = try await scanner.scan()

        // The executor's guard sees no folder (the setting was cleared after the scan).
        let report = await executor(fixture, folder: nil).clean(categories, using: scanner)
        #expect(report.failed.count == 1 && report.succeeded.isEmpty)
        #expect(FileManager.default.fileExists(atPath: worktree.path))
    }

    @Test func nothingIsRemovedOutsideTheCurrentReposFolder() async throws {
        let fixture = try GitFixture()
        let repo = try await fixture.repository("app")
        let worktree = try await fixture.worktree("kept", branch: "kept", of: repo)
        let scanner = fixture.scanner()
        let categories = try await scanner.scan()

        // The user pointed Settings somewhere else after the scan.
        let report = await executor(fixture, folder: fixture.outside).clean(categories, using: scanner)
        #expect(report.failed.count == 1 && report.succeeded.isEmpty)
        #expect(FileManager.default.fileExists(atPath: worktree.path))
    }
}
