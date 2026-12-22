import Foundation
import Testing
@testable import LastreCore

@Suite struct ProcessReaderTests {
    @Test func theTestProcessIsListedWithItsAbsolutePathAndWorkingDirectory() throws {
        let path = try #require(AppIdentity.executablePath(pid: getpid()))
        #expect(path.hasPrefix("/"))
        let cwd = PathGuard.resolve(URL(filePath: FileManager.default.currentDirectoryPath))

        let own = ProcessReader().runningProcesses().filter { $0.executable.path == path }

        #expect(own.contains { $0.workingDirectory.map(PathGuard.resolve)?.path == cwd.path })
    }

    @Test func aProgramLaunchedWithARelativePathShowsItsAbsolutePath() async throws {
        let folder = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appending(path: "lastre-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let up = String(repeating: "../", count: PathGuard.resolve(folder).pathComponents.count)
        let child = Process()
        child.executableURL = URL(filePath: "/bin/sh")
        child.arguments = ["-c", "cd \"$1\" && exec \(up)bin/sleep 30", "sh", folder.path]
        try child.run()
        defer {
            child.terminate()
            child.waitUntilExit()
        }

        var found: RunningProcess?
        for _ in 0..<200 where found == nil {
            found = ProcessReader().runningProcesses().first {
                $0.executable.path == "/bin/sleep"
                    && $0.workingDirectory.map(PathGuard.resolve)?.path == PathGuard.resolve(folder).path
            }
            if found == nil { try await Task.sleep(for: .milliseconds(50)) }
        }
        #expect(found != nil)
    }
}
