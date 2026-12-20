import Foundation

/// Whether a worktree's commit is already part of the main branch.
enum Merge {
    /// The refs a worktree is compared with: the repository's main branch, local and on `origin` when
    /// they exist. The name comes from `origin/HEAD`, else `main`, else `master`.
    static func targets(in repo: URL, git: Git) async -> [String] {
        var name: String?
        if let head = await git.output(["symbolic-ref", "--short", "refs/remotes/origin/HEAD"], in: repo),
           head.hasPrefix("origin/") {
            name = String(head.dropFirst("origin/".count))
        } else {
            for candidate in ["main", "master"] {
                if await exists("refs/heads/\(candidate)", in: repo, git: git) {
                    name = candidate
                    break
                }
            }
        }
        guard let name else { return [] }
        var refs: [String] = []
        for ref in ["refs/heads/\(name)", "refs/remotes/origin/\(name)"] {
            if await exists(ref, in: repo, git: git) { refs.append(ref) }
        }
        return refs
    }

    /// `head` is merged when it is an ancestor of a target, or when merging it into the target changes
    /// nothing (`merge-tree --write-tree` gives the target's own tree): that is what a squash merge
    /// leaves, which `branch --merged` doesn't see. A conflict, or any failure, counts as not merged.
    static func isMerged(head: String, targets: [String], in repo: URL, git: Git) async -> Bool {
        for target in targets {
            guard let ancestor = try? await git.run(["merge-base", "--is-ancestor", head, target], in: repo) else { continue }
            if ancestor.status == 0 { return true }
            guard ancestor.status == 1,
                  let merge = try? await git.run(["merge-tree", "--write-tree", target, head], in: repo),
                  merge.status == 0,
                  let tree = merge.stdout.split(separator: "\n").first.map(String.init),
                  let targetTree = await git.output(["rev-parse", "\(target)^{tree}"], in: repo)
            else { continue }
            if tree == targetTree { return true }
        }
        return false
    }

    private static func exists(_ ref: String, in repo: URL, git: Git) async -> Bool {
        (try? await git.run(["rev-parse", "--verify", "--quiet", ref], in: repo))?.status == 0
    }
}
