import Foundation
import Testing
@testable import LastreCore

@Suite struct SpotlightLauncherTests {
    let folder: URL
    let icon: URL
    let launcher: SpotlightLauncher

    init() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("SpotlightLauncherTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        icon = folder.appendingPathComponent("AppIcon.icns")
        try Data("icon".utf8).write(to: icon)
        launcher = SpotlightLauncher(applicationsFolder: folder.appendingPathComponent("Applications"))
    }

    @Test(arguments: [
        ("/opt/homebrew/Cellar/lastre/0.2.3/Lastre.app", "/opt/homebrew/opt/lastre/Lastre.app"),
        ("/usr/local/Cellar/lastre/HEAD-a6ae9df/Lastre.app", "/usr/local/opt/lastre/Lastre.app"),
        ("/opt/homebrew/opt/lastre/Lastre.app", "/opt/homebrew/opt/lastre/Lastre.app"),
    ])
    func optPathOfAKeg(bundlePath: String, expected: String) {
        #expect(SpotlightLauncher.optPath(forBundlePath: bundlePath) == expected)
    }

    @Test(arguments: ["/Applications/Lastre.app", "/Users/me/Projects/Lastre/build/Lastre.app"])
    func noOptPathOutsideHomebrew(bundlePath: String) {
        #expect(SpotlightLauncher.optPath(forBundlePath: bundlePath) == nil)
    }

    @Test func installWritesABundleThatOpensTheTarget() throws {
        #expect(launcher.status() == .missing)
        try launcher.install(target: "/opt/homebrew/opt/lastre/Lastre.app", icon: icon)
        #expect(launcher.status() == .installed)

        let contents = launcher.url.appendingPathComponent("Contents")
        let script = try String(contentsOf: contents.appendingPathComponent("MacOS/launcher"), encoding: .utf8)
        #expect(script == "#!/bin/sh\nexec /usr/bin/open '/opt/homebrew/opt/lastre/Lastre.app'\n")
        #expect(FileManager.default.isExecutableFile(atPath: contents.appendingPathComponent("MacOS/launcher").path))
        #expect(try Data(contentsOf: contents.appendingPathComponent("Resources/AppIcon.icns")) == Data("icon".utf8))

        let plist = try #require(NSDictionary(contentsOf: contents.appendingPathComponent("Info.plist")))
        #expect(plist["CFBundleIdentifier"] as? String == SpotlightLauncher.bundleIdentifier)
        #expect(plist["CFBundleExecutable"] as? String == "launcher")
        #expect(plist["LSUIElement"] as? Bool == true)
    }

    @Test func installReplacesAnEarlierLauncher() throws {
        try launcher.install(target: "/old/Lastre.app", icon: icon)
        try launcher.install(target: "/new/Lastre.app", icon: icon)
        let script = try String(
            contentsOf: launcher.url.appendingPathComponent("Contents/MacOS/launcher"), encoding: .utf8)
        #expect(script.contains("'/new/Lastre.app'"))
    }

    @Test func removeDeletesTheLauncher() throws {
        try launcher.install(target: "/opt/homebrew/opt/lastre/Lastre.app", icon: icon)
        try launcher.remove()
        #expect(launcher.status() == .missing)
        try launcher.remove()
    }

    @Test func aForeignAppIsNeverReplacedOrDeleted() throws {
        let contents = launcher.url.appendingPathComponent("Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let plist: NSDictionary = ["CFBundleIdentifier": "com.example.Other"]
        plist.write(to: contents.appendingPathComponent("Info.plist"), atomically: true)

        #expect(launcher.status() == .foreign)
        #expect(throws: SpotlightLauncher.Failure.foreignBundle) {
            try launcher.install(target: "/opt/homebrew/opt/lastre/Lastre.app", icon: icon)
        }
        #expect(throws: SpotlightLauncher.Failure.foreignBundle) { try launcher.remove() }
        #expect(FileManager.default.fileExists(atPath: contents.appendingPathComponent("Info.plist").path))
    }

    @Test func quotesTargetsForTheShell() {
        #expect(SpotlightLauncher.shellQuoted("/a b/it's.app") == "'/a b/it'\\''s.app'")
    }
}
