import Foundation
import Testing
@testable import LastreCore

@Suite struct WorktreesScannerTests {
    static let merged = WorktreesScanner.mergedCategory
    static let unmerged = WorktreesScanner.unmergedCategory

    // MARK: Merge detection

    @Test func aFreshBranchAtMainIsMergedAndClean() async throws {
        let fixture = try GitFixture()
        let repo = try await fixture.repository("app")
        _ = try await fixture.worktree("fresh", branch: "fresh", of: repo)

        let categories = try await fixture.scanner().scan()
        let item = try #require(categories.item(named: "fresh"))
        #expect(categories.category(of: "fresh") == Self.merged)
        #expect(item.lock == nil)
        #expect(item.detail == ["app", "fresh"])
        #expect(item.bytes > 0)
        #expect(item.date != nil)
        #expect(categories.first?.isSafe == true)
        #expect(categories.first?.defaultSelection == [item.id])
        guard case let .gitWorktreeRemove(actionRepo, path)? = item.actions.first else { Issue.record("no action"); return }
        #expect(PathGuard.resolve(actionRepo) == PathGuard.resolve(repo))
        #expect(path.lastPathComponent == "fresh")
    }

    @Test func aBranchMergedByFastForwardIsMerged() async throws {
        let fixture = try GitFixture()
        let repo = try await fixture.repository("app")
        let worktree = try await fixture.worktree("ff", branch: "ff", of: repo)
        try await fixture.commit("ff\n", in: worktree)
        try await fixture.git("merge", "-q", "--ff-only", "ff", in: repo)

        let categories = try await fixture.scanner().scan()
        #expect(categories.category(of: "ff") == Self.merged)
    }

    @Test func aSquashMergedBranchIsMerged() async throws {
        let fixture = try GitFixture()
        let repo = try await fixture.repository("app")
        let worktree = try await fixture.worktree("squashed", branch: "squashed", of: repo)
        try await fixture.commit("one\n", in: worktree, message: "one")
        try await fixture.commit("two\n", in: worktree, message: "two")
        try await fixture.git("merge", "--squash", "squashed", in: repo)
        try await fixture.git("commit", "-q", "-m", "squash", in: repo)
        // Main moves on in another file (an edit to the same file would conflict: not merged, the safe side).
        try fixture.write("other\n", to: "other.txt", in: repo)
        try await fixture.git("add", "-A", in: repo)
        try await fixture.git("commit", "-q", "-m", "main moves on", in: repo)

        // `branch --merged` doesn't see this one: the branch's commits aren't ancestors of main.
        #expect(try await fixture.git("branch", "--merged", "main", in: repo).contains("squashed") == false)
        let categories = try await fixture.scanner().scan()
        #expect(categories.category(of: "squashed") == Self.merged)
    }

    @Test func aBranchWithANewCommitIsNotMerged() async throws {
        let fixture = try GitFixture()
        let repo = try await fixture.repository("app")
        let worktree = try await fixture.worktree("wip", branch: "wip", of: repo)
        try await fixture.commit("new work\n", in: worktree)

        let categories = try await fixture.scanner().scan()
        #expect(categories.category(of: "wip") == Self.unmerged)
        #expect(categories.first { $0.id == Self.unmerged }?.isSafe == false)
        #expect(categories.first { $0.id == Self.unmerged }?.defaultSelection == [])
        #expect(categories.item(named: "wip")?.lock == nil)
    }

    @Test func aSquashThatConflictsWithMainIsNotMerged() async throws {
        let fixture = try GitFixture()
        let repo = try await fixture.repository("app")
        let worktree = try await fixture.worktree("clash", branch: "clash", of: repo)
        try await fixture.commit("from the branch\n", in: worktree)
        try await fixture.commit("from main\n", in: repo)

        let categories = try await fixture.scanner().scan()
        #expect(categories.category(of: "clash") == Self.unmerged)
    }

    // MARK: Locks

    @Test func uncommittedChangesLockTheWorktreeAndMoveItOutOfTheSafeCategory() async throws {
        let fixture = try GitFixture()
        let repo = try await fixture.repository("app")
        let modified = try await fixture.worktree("modified", branch: "modified", of: repo)
        try fixture.write("edited\n", to: "file", in: modified)
        let untracked = try await fixture.worktree("untracked", branch: "untracked", of: repo)
        try fixture.write("x\n", to: "new.txt", in: untracked)

        let categories = try await fixture.scanner().scan()
        for name in ["modified", "untracked"] {
            #expect(categories.item(named: name)?.lock == .uncommittedChanges)
            #expect(categories.category(of: name) == Self.unmerged)
        }
        #expect(categories.reclaimableBytes == 0)
    }

    @Test func aWorktreeLockedByGitReportsItsReason() async throws {
        let fixture = try GitFixture()
        let repo = try await fixture.repository("app")
        let worktree = try await fixture.worktree("held", branch: "held", of: repo)
        try await fixture.git("worktree", "lock", "--reason", "claude agent (pid 1)", worktree.path, in: repo)

        let categories = try await fixture.scanner().scan()
        #expect(categories.item(named: "held")?.lock == .gitLocked("claude agent (pid 1)"))
        #expect(categories.category(of: "held") == Self.merged)
        #expect(categories.first?.defaultSelection == [])
    }

    @Test func aProcessWorkingInsideLocksTheWorktree() async throws {
        let fixture = try GitFixture()
        let repo = try await fixture.repository("app")
        let busy = try await fixture.worktree("busy", branch: "busy", of: repo)
        let process = Process()
        process.executableURL = URL(filePath: "/bin/sleep")
        process.arguments = ["30"]
        process.currentDirectoryURL = busy
        try process.run()
        defer { process.terminate() }

        let categories = try await fixture.scanner().scan()
        #expect(categories.item(named: "busy")?.lock == .inUse)
    }

    @Test func aDetachedWorktreeWithCommitsNoRefHasIsLocked() async throws {
        let fixture = try GitFixture()
        let repo = try await fixture.repository("app")
        let lost = try await fixture.worktree("lost", of: repo)
        try await fixture.commit("only here\n", in: lost)
        let onMain = try await fixture.worktree("on-main", of: repo)

        let categories = try await fixture.scanner().scan()
        #expect(categories.item(named: "lost")?.lock == .unreachableCommits)
        #expect(categories.category(of: "lost") == Self.unmerged)
        #expect(categories.item(named: "lost")?.detail.last?.hasPrefix("detached ") == true)
        #expect(categories.item(named: "on-main")?.lock == nil)
        #expect(categories.category(of: "on-main") == Self.merged)
        _ = onMain
    }

    // MARK: What is listed

    @Test func onlyWorktreesInsideTheFolderAreListedAndNeverTheMainCheckout() async throws {
        let fixture = try GitFixture()
        let repo = try await fixture.repository("app")
        let nested = try await fixture.repository("pocket", in: fixture.root.appending(path: "group"))
        _ = try await fixture.worktree("inside", branch: "inside", of: repo)
        _ = try await fixture.worktree("nested-wt", branch: "nested-wt", of: nested)
        _ = try await fixture.worktree("elsewhere", branch: "elsewhere", of: repo, at: fixture.outside)

        let categories = try await fixture.scanner().scan()
        let names = categories.flatMap(\.items).compactMap { item -> String? in
            if case let .verbatim(name) = item.name { name } else { nil }
        }
        #expect(names.sorted() == ["inside", "nested-wt"])
    }

    @Test func aPrunableWorktreeIsNotListed() async throws {
        let fixture = try GitFixture()
        let repo = try await fixture.repository("app")
        let vanished = try await fixture.worktree("vanished", branch: "vanished", of: repo)
        try FileManager.default.removeItem(at: vanished)

        let categories = try await fixture.scanner().scan()
        #expect(categories.item(named: "vanished") == nil)
    }

    @Test func pathsWithSpacesAndNonASCIICharactersWork() async throws {
        let fixture = try GitFixture()
        let repo = try await fixture.repository("mi app")
        _ = try await fixture.worktree("árbol de trabajo", branch: "arbol", of: repo)

        let categories = try await fixture.scanner().scan()
        #expect(categories.category(of: "árbol de trabajo") == Self.merged)
    }

    // MARK: Repositories folder

    @Test func withoutAFolderNothingRuns() async throws {
        let fixture = try GitFixture()
        _ = try await fixture.repository("app")
        let runner = RecordingRunner()
        let unset = WorktreesScanner(root: { nil }, runner: runner, home: fixture.home)
        let missing = WorktreesScanner(root: { fixture.base.appending(path: "gone") }, runner: runner, home: fixture.home)
        let tooBroad = WorktreesScanner(root: { fixture.home }, runner: runner, home: fixture.home)
        for scanner in [unset, missing, tooBroad] {
            #expect(try await scanner.scan().isEmpty)
        }
        #expect(runner.calls == 0)
        #expect(unset.cacheKey == nil)
    }

    @Test func theCacheKeyIsTheFolder() throws {
        let fixture = try GitFixture()
        #expect(fixture.scanner().cacheKey == fixture.root.path)
        #expect(fixture.scanner(root: fixture.outside).cacheKey == fixture.outside.path)
    }

    // MARK: Revalidation

    @Test func revalidateSeesChangesMadeAfterTheScan() async throws {
        let fixture = try GitFixture()
        let repo = try await fixture.repository("app")
        let worktree = try await fixture.worktree("later", branch: "later", of: repo)
        let held = try await fixture.worktree("held", branch: "held", of: repo)
        let scanner = fixture.scanner()
        let categories = try await scanner.scan()
        let items = categories.flatMap(\.items)
        #expect(items.allSatisfy { $0.lock == nil })
        #expect(await scanner.revalidate(items).isEmpty)

        try fixture.write("dirty\n", to: "file", in: worktree)
        try await fixture.git("worktree", "lock", held.path, in: repo)
        let locks = await scanner.revalidate(items)
        #expect(locks[try #require(categories.item(named: "later")).id] == .uncommittedChanges)
        #expect(locks[try #require(categories.item(named: "held")).id] == .gitLocked(nil))
    }

    /// A pull request checked out detached and squash-merged: no ref contains its commit, but it's
    /// merged. Revalidation must agree with the scan, or the executor skips it without a word.
    @Test func revalidateLetsASquashMergedDetachedWorktreeGo() async throws {
        let fixture = try GitFixture()
        let repo = try await fixture.repository("app")
        let pr = try await fixture.worktree("pr", of: repo)
        try await fixture.commit("change\n", in: pr, message: "change")
        let head = try await fixture.git("rev-parse", "HEAD", in: pr).trimmingCharacters(in: .whitespacesAndNewlines)
        try await fixture.git("merge", "--squash", head, in: repo)
        try await fixture.git("commit", "-q", "-m", "squash", in: repo)
        let lost = try await fixture.worktree("lost", of: repo)
        try await fixture.commit("only here\n", in: lost)

        let scanner = fixture.scanner()
        let categories = try await scanner.scan()
        let prItem = try #require(categories.item(named: "pr"))
        #expect(categories.category(of: "pr") == Self.merged)
        #expect(prItem.lock == nil)

        let locks = await scanner.revalidate(categories.flatMap(\.items))
        #expect(locks[prItem.id] == nil)
        #expect(locks[try #require(categories.item(named: "lost")).id] == .unreachableCommits)
    }

    @Test func revalidateLocksEverythingWhenTheFolderIsGone() async throws {
        let fixture = try GitFixture()
        let repo = try await fixture.repository("app")
        _ = try await fixture.worktree("w", branch: "w", of: repo)
        let items = try await fixture.scanner().scan().flatMap(\.items)
        let unset = WorktreesScanner(root: { nil }, runner: GitFixture.runner, home: fixture.home)
        let locks = await unset.revalidate(items)
        #expect(locks.count == items.count && locks.values.allSatisfy { $0 == .reposFolderUnavailable })
    }

    @Test func revalidateTreatsARepositoryGitCannotListAsInUse() async throws {
        let fixture = try GitFixture()
        let repo = try await fixture.repository("app")
        _ = try await fixture.worktree("w", branch: "w", of: repo)
        let scanner = fixture.scanner()
        let items = try await scanner.scan().flatMap(\.items)
        try FileManager.default.removeItem(at: repo.appending(path: ".git"))

        let locks = await scanner.revalidate(items)
        #expect(locks[try #require(items.first).id] == .inUse)
    }
}
