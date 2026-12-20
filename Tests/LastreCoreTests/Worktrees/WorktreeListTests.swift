import Foundation
import Testing
@testable import LastreCore

@Suite struct WorktreeListTests {
    /// Real `git worktree list --porcelain -z` output (anonymized) with NULs written as `|`.
    static func data(_ text: String) -> Data {
        Data(text.replacingOccurrences(of: "|", with: "\0").utf8)
    }

    static let sample = data(
        "worktree /p/repo|HEAD 1111111111111111111111111111111111111111|branch refs/heads/main||"
        + "worktree /p/repo/.claude/worktrees/agent-a1|HEAD 2222222222222222222222222222222222222222|branch refs/heads/worktree-agent-a1|locked claude agent a1 (pid 42)||"
        + "worktree /p/repo/.claude/worktrees/loose|HEAD 3333333333333333333333333333333333333333|detached||"
        + "worktree /p/wt with spaces é/日本|HEAD 4444444444444444444444444444444444444444|branch refs/heads/feat/x|locked||"
        + "worktree /gone/away|HEAD 5555555555555555555555555555555555555555|detached|prunable gitdir file points to non-existent location||"
    )

    @Test func skipsTheMainWorktreeAndReadsEveryAttribute() {
        let list = WorktreeList.parse(Self.sample)
        #expect(list.map(\.path.path) == [
            "/p/repo/.claude/worktrees/agent-a1", "/p/repo/.claude/worktrees/loose", "/p/wt with spaces é/日本", "/gone/away",
        ])
        #expect(list[0].branch == "worktree-agent-a1")
        #expect(list[0].isLocked && list[0].lockReason == "claude agent a1 (pid 42)")
        #expect(list[1].isDetached && list[1].branch == nil && !list[1].isLocked)
        #expect(list[1].head == "3333333333333333333333333333333333333333")
        #expect(list[2].branch == "feat/x" && list[2].isLocked && list[2].lockReason == nil)
        #expect(list[3].isPrunable && list[3].isDetached)
    }

    @Test func bareEntriesAndEmptyOutputGiveNothing() {
        #expect(WorktreeList.parse(Data()).isEmpty)
        let bare = Self.data("worktree /p/repo.git|bare||worktree /p/wt|HEAD 1111|branch refs/heads/a||")
        #expect(WorktreeList.parse(bare).map(\.path.path) == ["/p/wt"])
        let bareMain = Self.data("worktree /p/repo.git|bare||")
        #expect(WorktreeList.parse(bareMain).isEmpty)
    }
}
