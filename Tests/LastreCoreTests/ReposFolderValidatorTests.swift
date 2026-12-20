import Foundation
import Testing
@testable import LastreCore

@Suite struct ReposFolderValidatorTests {
    /// A temporary "home" with `Projects`, `Library/Caches` and a plain file.
    private func withHome(_ body: (URL) throws -> Void) throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("lastre-validator-\(UUID().uuidString)")
        try fm.createDirectory(at: root.appendingPathComponent("Projects"), withIntermediateDirectories: true)
        try fm.createDirectory(at: root.appendingPathComponent("Library/Caches"), withIntermediateDirectories: true)
        fm.createFile(atPath: root.appendingPathComponent("file.txt").path, contents: Data())
        defer { try? fm.removeItem(at: root) }
        try body(root)
    }

    @Test func acceptsAnOrdinaryFolder() throws {
        try withHome { home in
            #expect(ReposFolderValidator.validate(home.appendingPathComponent("Projects"), home: home) == nil)
        }
    }

    @Test func rejectsAMissingFolder() throws {
        try withHome { home in
            #expect(ReposFolderValidator.validate(home.appendingPathComponent("Nope"), home: home) == .missing)
        }
    }

    @Test func rejectsAFile() throws {
        try withHome { home in
            #expect(ReposFolderValidator.validate(home.appendingPathComponent("file.txt"), home: home) == .notDirectory)
        }
    }

    @Test func rejectsRootHomeAndLibrary() throws {
        try withHome { home in
            #expect(ReposFolderValidator.validate(URL(filePath: "/"), home: home) == .tooBroad)
            #expect(ReposFolderValidator.validate(home, home: home) == .tooBroad)
            #expect(ReposFolderValidator.validate(home.appendingPathComponent("Library"), home: home) == .tooBroad)
            #expect(ReposFolderValidator.validate(home.appendingPathComponent("Library/Caches"), home: home) == .tooBroad)
        }
    }

    @Test func resolvesSymlinksBeforeComparing() throws {
        try withHome { home in
            let link = home.appendingPathComponent("Projects/link")
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: home)
            #expect(ReposFolderValidator.validate(link, home: home) == .tooBroad)
        }
    }
}
