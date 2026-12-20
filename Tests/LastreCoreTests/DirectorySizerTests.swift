import Foundation
import Testing
@testable import LastreCore

@Suite struct DirectorySizerTests {
    @Test func sumsTheTreeAndMatchesDu() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let nested = root.appending(path: "a/b")
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try Data(count: 100_000).write(to: root.appending(path: "one"))
        try Data(count: 250_000).write(to: nested.appending(path: "two"))

        let bytes = try DirectorySizer.allocatedBytes(of: root)
        #expect(bytes >= 350_000)
        #expect(bytes < 400_000)

        let du = Process()
        let pipe = Pipe()
        du.executableURL = URL(filePath: "/usr/bin/du")
        du.arguments = ["-sk", root.path]
        du.standardOutput = pipe
        try du.run()
        let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        du.waitUntilExit()
        let kilobytes = try #require(Int64(output.split(whereSeparator: \.isWhitespace).first ?? ""))
        #expect(abs(bytes - kilobytes * 1024) <= 64 * 1024)
    }

    @Test func missingPathIsZero() throws {
        #expect(try DirectorySizer.allocatedBytes(of: URL(filePath: "/nonexistent/\(UUID().uuidString)")) == 0)
    }

    @Test func aSingleFileIsItsOwnSize() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        try Data(count: 50_000).write(to: file)
        #expect(try DirectorySizer.allocatedBytes(of: file) >= 50_000)
    }
}
