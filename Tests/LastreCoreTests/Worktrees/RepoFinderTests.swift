import Foundation
import Testing
@testable import LastreCore

@Suite struct RepoFinderTests {
    @Test func findsRepositoriesAtDepthOneAndTwoOnly() throws {
        let fileManager = FileManager.default
        let base = fileManager.temporaryDirectory.resolvingSymlinksInPath().appending(path: UUID().uuidString)
        defer { try? fileManager.removeItem(at: base) }
        func directory(_ path: String) throws { try fileManager.createDirectory(at: base.appending(path: path), withIntermediateDirectories: true) }

        try directory("a/.git")                          // depth 1
        try directory("group/b/.git")                    // depth 2
        try directory(".skills/.git")                    // hidden repository
        try directory("group/deep/c/.git")               // depth 3: too deep
        try directory("a/nested/.git")                   // inside a repository: never entered
        try directory("node_modules/x/.git")             // skipped folder
        try directory("group/.claude/y/.git")            // skipped folder
        try directory("plain/readme")                    // not a repository
        try directory("target")
        try Data().write(to: base.appending(path: "target/.git"))   // a linked worktree has a `.git` file
        try fileManager.createSymbolicLink(at: base.appending(path: "link"), withDestinationURL: base.appending(path: "a"))
        try Data().write(to: base.appending(path: "file.txt"))

        let found = RepoFinder.find(root: base).map { PathGuard.resolve($0).path.replacingOccurrences(of: PathGuard.resolve(base).path, with: "") }
        #expect(found == ["/.skills", "/a", "/group/b"], "\(found)")
    }

    @Test func aMissingRootGivesNothing() {
        #expect(RepoFinder.find(root: URL(filePath: "/nonexistent-\(UUID().uuidString)")).isEmpty)
    }
}
