# 5. Developer cleanup safety

Status: accepted

## Context

The Development block deletes real data: simulators, DerivedData and worktrees. The source of truth for what is safe to delete is `~/kDrive/System/Tools/dev-disk-cleanup/dev-disk-cleanup.sh`, which asks before every category and re-checks Xcode right before asking. A menu bar app shows the list long before the user confirms, so what was true at scan time may not be at deletion time (a simulator boots, Xcode opens, a worktree gets changes).

## Decision

- **Deletions are data, not closures.** A `CleanupItem` carries `[CleanupAction]`: empty a directory, remove a directory, `simctl …`, or `git worktree remove`. Data can be stored in the disk cache, compared in tests and checked against an allowlist before it runs.
- **The script's paths are the allowlist.** `PathGuard` accepts only the roots the script touches (`CoreSimulator/Devices`, `Xcode/DerivedData`, `Xcode/DocumentationCache`, `Xcode/UserData/Previews`, the Carthage and SwiftPM caches). Paths are standardized and symlinks resolved first (also in the part that doesn't exist yet), so `..` and a link pointing outside are rejected. Removing a directory needs a path strictly below a root; emptying accepts the root. `simctl` accepts only the script's invocations (`erase`, `delete`, `runtime delete`, `--set previews delete all`). Worktrees must be strictly below `~/Projects`, and never the repo's own checkout. Anything else throws and the item counts as failed.
- **Revalidation before each item.** Right before an item runs, the scanner says again whether it is locked (`revalidate`), and `pgrep -x Xcode` is checked for XCODE_SENSITIVE categories. A locked item is skipped and reported, never deleted. The UI also locks sensitive categories at scan time, but that is only a hint.
- **One serial executor.** A single `CleanupExecutor` actor runs batches one after another (an explicit queue, because actor methods interleave at every `await`) and items one after another, like the script. Cleaning a section cancels that section's scan, and a new scan starts when the batch ends.
- **No `--force` and no Trash.** `git worktree remove` is never given `--force`: git itself refuses a worktree with changes. Nothing goes to the Trash, which wouldn't free space and isn't what the script does.
- **Locks are a closed enum.** `LockReason` lists every reason (`booted`, `xcodeRunning`, `uncommittedChanges`, `gitLocked`, `inUse`, `unreachableCommits`) and the catalog holds their texts. The core has no strings, and a section never edits the enum.
- **"Freed X GB" is an estimate.** It is the sum of the sizes of the items deleted successfully, not a `df` difference, which APFS local snapshots and other processes skew.
- **Sizes without `du`.** `FileManager`'s enumerator with `totalFileAllocatedSizeKey` gives the same result as `du -sk` (hard links counted once per link, 0.02 % apart on 33,000 files) in the same time, without launching a process, and it checks for cancellation. External tools (`git`, `xcrun`, `pgrep`) run by absolute path in `/usr/bin` through a `ProcessRunner` with a timeout, because an app launched from Finder has a minimal `PATH`. `GIT_OPTIONAL_LOCKS=0` keeps `git status` from taking `index.lock` in worktrees that agents are working in.
- **For the Worktrees section:** squash-merged branches are detected with `git merge-tree`, and `git worktree prune` is never run.

## Consequences

- A new cleanup section implements `CleanupScanner`, registers it in one place (`CleanupClient.registeredScanners`) and describes its deletions as actions; it never runs a command itself.
- A new kind of deletion is a new `CleanupAction` case, which forces a decision in `PathGuard` and the executor.
- Safety lives in tests that don't need the real disk: `PathGuardTests`, `CleanupExecutorTests` (revalidation, serial execution, freed bytes, failures) and the cache tests.
- The cost of revalidating per item is one `pgrep` and one `revalidate` call per item, negligible next to the deletion.
