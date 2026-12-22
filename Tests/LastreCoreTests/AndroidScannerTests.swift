import Foundation
import Testing
@testable import LastreCore

@Suite struct AndroidScannerTests {
    /// `pgrep` answers only: nothing matches until told otherwise.
    final class FakePgrep: CommandRunning, @unchecked Sendable {
        private let lock = NSLock()
        private var emulator = CommandResult(status: 1)
        private var gradle = CommandResult(status: 1)
        private var fails = false
        private var calls: [[String]] = []

        func setEmulators(_ lines: String...) {
            lock.withLock { emulator = CommandResult(status: 0, stdout: lines.map { $0 + "\n" }.joined()) }
        }
        func setGradle(status: Int32) { lock.withLock { gradle = CommandResult(status: status) } }
        func setFailing(_ failing: Bool) { lock.withLock { fails = failing } }
        var recorded: [[String]] { lock.withLock { calls } }

        func run(_ executable: URL, _ arguments: [String], timeout: Duration) async throws -> CommandResult {
            try lock.withLock {
                calls.append([executable.path] + arguments)
                if fails { throw CommandError.timedOut }
                return arguments.first == "-lf" ? emulator : gradle
            }
        }
    }

    /// A fake home in a temporary folder.
    struct Sandbox {
        let base: URL
        let home: URL
        let runner = FakePgrep()

        init() throws {
            base = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
            home = PathGuard.resolve(base.appending(path: "home"))
            try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        }

        func cleanup() { try? FileManager.default.removeItem(at: base) }

        func url(_ path: String) -> URL { home.appending(path: path) }

        func folder(_ path: String) throws {
            try FileManager.default.createDirectory(at: url(path), withIntermediateDirectories: true)
        }

        /// A folder with a file in it, so it weighs something.
        func content(_ path: String) throws {
            try folder(path)
            try Data(count: 8192).write(to: url(path + "/data"))
        }

        func write(_ path: String, _ text: String) throws {
            try FileManager.default.createDirectory(
                at: url(path).deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: url(path))
        }

        func link(_ path: String, to target: URL) throws {
            try FileManager.default.createDirectory(
                at: url(path).deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.createSymbolicLink(at: url(path), withDestinationURL: target)
        }

        static func image(_ api: String) -> String { "system-images/\(api)/google_apis/arm64-v8a" }

        func systemImage(_ api: String) throws {
            try content("Library/Android/sdk/" + Self.image(api))
        }

        /// An AVD with its `.ini`, `config.ini` and a Quick Boot and a named snapshot.
        func avd(_ id: String, image api: String, at directory: String = ".android/avd") throws {
            let folder = "\(directory)/\(id).avd"
            try write(".android/avd/\(id).ini", "avd.ini.encoding=UTF-8\npath=\(url(folder).path)\n")
            try write(folder + "/config.ini",
                      "avd.ini.displayname=Phone \(id)\nimage.sysdir.1=\(Self.image(api))/\n")
            try content(folder + "/snapshots/default_boot")
            try content(folder + "/snapshots/mine")
        }

        func scanner(minItemBytes: Int64 = 1) -> AndroidScanner {
            AndroidScanner(home: home, runner: runner, minItemBytes: minItemBytes)
        }

        /// Scans, checking that `PathGuard` accepts everything listed.
        func scan() async throws -> [CleanupCategory] {
            let categories = try await scanner().scan()
            let guardian = PathGuard(home: home)
            for item in categories.flatMap(\.items) {
                for action in item.actions { try guardian.validate(action) }
            }
            return categories
        }
    }

    private static func names(_ categories: [CleanupCategory], _ id: String) -> [String] {
        (categories.first { $0.id == id }?.items ?? []).map { item in
            switch item.name {
            case let .verbatim(text): text
            case let .localized(key, _): key
            }
        }.sorted()
    }

    private static func items(_ categories: [CleanupCategory]) -> [CleanupItem] { categories.flatMap(\.items) }

    /// One item of each category: AVD `a`, a free image, the Gradle cache, an old Gradle and an NDK.
    private static func fill(_ sandbox: Sandbox) throws {
        try sandbox.systemImage("android-36")
        try sandbox.systemImage("android-35")
        try sandbox.avd("a", image: "android-36")
        try sandbox.content(".gradle/caches/modules-2")
        try sandbox.content(".gradle/wrapper/dists/gradle-9.5.0-all")
        try sandbox.content(".gradle/wrapper/dists/gradle-9.10.0-all")
        try sandbox.content("Library/Android/sdk/ndk/28.2.13676358")
    }

    @Test func listsEachCategoryInOrder() async throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanup() }
        try Self.fill(sandbox)
        let categories = try await sandbox.scan()
        #expect(categories.map(\.id) == [
            "android.snapshots", "android.systemImages", "android.gradleCache", "android.gradleDists", "android.ndk",
        ])
        #expect(categories.map(\.isSafe) == [true, true, true, true, false])
        #expect(Self.names(categories, "android.snapshots") == ["Phone a"])
        #expect(Self.names(categories, "android.systemImages") == ["android-35"])
        #expect(categories[1].items.first?.detail == ["google_apis", "arm64-v8a"])
        #expect(Self.names(categories, "android.gradleCache") == ["Gradle cache"])
        #expect(Self.names(categories, "android.gradleDists") == ["Gradle 9.5.0"])
        #expect(categories[3].items.first?.detail == ["all"])
        #expect(Self.names(categories, "android.ndk") == ["NDK 28.2.13676358"])
        #expect(Self.items(categories).allSatisfy { $0.lock == nil })
        // Named snapshots are never listed.
        #expect(categories[0].items.first?.actions.count == 1)
        guard case let .removeDirectory(snapshot)? = categories[0].items.first?.actions.first else {
            Issue.record("No snapshot action")
            return
        }
        #expect(snapshot.lastPathComponent == "default_boot")
    }

    @Test func nothingIsListedInAnEmptyHome() async throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanup() }
        #expect(!AndroidPaths.exists(home: sandbox.home))
        #expect(try await sandbox.scan().isEmpty)
        try sandbox.folder(".gradle")
        #expect(AndroidPaths.exists(home: sandbox.home))
    }

    @Test func itemsUnderTwentyMegabytesAreLeftOut() async throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanup() }
        try sandbox.folder("Library/Android/sdk/ndk/1")
        try sandbox.folder("Library/Android/sdk/ndk/2")
        let threshold: Int64 = 20 * 1_048_576
        let scanner = AndroidScanner(
            home: sandbox.home, runner: sandbox.runner,
            sizer: { $0.lastPathComponent == "1" ? threshold - 1 : threshold })
        #expect(Self.names(try await scanner.scan(), "android.ndk") == ["NDK 2"])
    }

    @Test func keepsEveryFolderOfTheHighestGradleVersion() async throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanup() }
        for name in ["gradle-9.5.0-all", "gradle-9.5-bin", "gradle-9.10.0-all", "gradle-9.10-bin",
                     "gradle-9.10.0-rc-1-bin", "gradle-9.9.0-rc-2-bin", "gradle-8.14.3-bin",
                     "gradle-nightly", "other-1.0-bin"] {
            try sandbox.content(".gradle/wrapper/dists/" + name)
        }
        #expect(Self.names(try await sandbox.scan(), "android.gradleDists")
            == ["Gradle 8.14.3", "Gradle 9.5", "Gradle 9.5.0", "Gradle 9.9.0-rc-2"])
    }

    @Test(arguments: ["unreadableConfig", "noSysdir", "unreadableINI", "iniWithoutPath", "strayFolder",
                      "unmountedVolume", "brokenLink", "brokenAVDFolder"])
    func noImageIsOfferedWhenAnAVDCannotBeRead(problem: String) async throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanup() }
        try sandbox.systemImage("android-35")
        let notText = Data([0xFF, 0xFE, 0xFF])
        switch problem {
        case "unreadableConfig":
            try sandbox.avd("a", image: "android-36")
            try notText.write(to: sandbox.url(".android/avd/a.avd/config.ini"))
        case "noSysdir":
            try sandbox.avd("a", image: "android-36")
            try sandbox.write(".android/avd/a.avd/config.ini", "avd.ini.displayname=A\n")
        case "unreadableINI":
            try sandbox.folder(".android/avd")
            try notText.write(to: sandbox.url(".android/avd/a.ini"))
        case "iniWithoutPath":
            try sandbox.write(".android/avd/a.ini", "target=android-36\n")
        case "strayFolder":
            try sandbox.folder(".android/avd/stray.avd")
        case "unmountedVolume":
            try sandbox.write(".android/avd/a.ini", "path=/Volumes/\(UUID().uuidString)/a.avd\n")
        case "brokenLink":
            try sandbox.link("disk", to: sandbox.base.appending(path: "gone"))
            try sandbox.write(".android/avd/a.ini", "path=\(sandbox.url("disk/a.avd").path)\n")
        default:
            try sandbox.link(".android/avd", to: sandbox.base.appending(path: "gone"))
        }
        #expect(Self.names(try await sandbox.scan(), "android.systemImages").isEmpty)
    }

    @Test func theINIOfADeletedAVDIsIgnored() async throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanup() }
        try sandbox.systemImage("android-35")
        try sandbox.write(".android/avd/gone.ini", "path=\(sandbox.url(".android/avd/gone.avd").path)\n")
        #expect(Self.names(try await sandbox.scan(), "android.systemImages") == ["android-35"])
    }

    @Test func anAVDElsewhereHasNoSnapshotButItsImagesCount() async throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanup() }
        try sandbox.systemImage("android-35")
        try sandbox.systemImage("android-36")
        try sandbox.avd("a", image: "android-36", at: "elsewhere")
        // An absolute `image.sysdir` and a second key.
        try sandbox.write(
            ".android/avd/noini.avd/config.ini",
            "image.sysdir.1=\(sandbox.url("Library/Android/sdk/" + Sandbox.image("android-36")).path)/\n"
                + "image.sysdir.2 = \(Sandbox.image("android-35"))/\n")
        let categories = try await sandbox.scan()
        #expect(Self.names(categories, "android.snapshots").isEmpty)
        #expect(Self.names(categories, "android.systemImages").isEmpty)
    }

    @Test func linkedBaseFoldersAreListed() async throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanup() }
        for (link, target) in [(".gradle", "gradle"), ("Library/Android/sdk", "sdk"), (".android", "android")] {
            let target = sandbox.base.appending(path: target)
            try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
            try sandbox.link(link, to: target)
        }
        try Self.fill(sandbox)
        let categories = try await sandbox.scan()
        #expect(categories.map(\.items.count) == [1, 1, 1, 1, 1])
    }

    @Test func linksBelowTheBasesAreNotListed() async throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanup() }
        try Self.fill(sandbox)
        let target = sandbox.base.appending(path: "target")
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        try Data(count: 8192).write(to: target.appending(path: "data"))
        for path in [".gradle/caches", "Library/Android/sdk/ndk/28.2.13676358",
                     ".android/avd/a.avd/snapshots/default_boot"] {
            try FileManager.default.removeItem(at: sandbox.url(path))
            try sandbox.link(path, to: target)
        }
        let categories = try await sandbox.scan()
        #expect(categories.map(\.id) == ["android.systemImages", "android.gradleDists"])
    }

    // MARK: Locks

    private static func lock(_ categories: [CleanupCategory], _ name: String) -> LockReason? {
        items(categories).first { $0.name == .verbatim(name) }?.lock
    }

    @Test func onlyTheRunningEmulatorIsLocked() async throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanup() }
        try sandbox.avd("a", image: "android-36")
        try sandbox.avd("b", image: "android-36")
        for line in ["12 /sdk/emulator/qemu/qemu-system-aarch64 -netdelay none -avd a", "12 qemu-system-aarch64 @a"] {
            sandbox.runner.setEmulators(line)
            let categories = try await sandbox.scan()
            #expect(Self.lock(categories, "Phone a") == .emulatorRunning)
            #expect(Self.lock(categories, "Phone b") == nil)
        }
        #expect(sandbox.runner.recorded.contains(["/usr/bin/pgrep", "-lf", "qemu-system"]))
    }

    @Test func everyEmulatorIsLockedWhenOneCannotBeRead() async throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanup() }
        try sandbox.avd("a", image: "android-36")
        try sandbox.avd("b", image: "android-36")
        sandbox.runner.setEmulators("12 qemu-system-aarch64 -avd a", "13 qemu-system-aarch64 -no-window")
        let categories = try await sandbox.scan()
        #expect(Self.items(categories).map(\.lock) == [.emulatorRunning, .emulatorRunning])
    }

    @Test func theRunningEmulatorIsMatchedIgnoringCase() async throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanup() }
        try sandbox.avd("Pixel_9", image: "android-36")
        try sandbox.avd("other", image: "android-36")
        let scanner = sandbox.scanner()
        let items = Self.items(try await scanner.scan())
        for line in ["12 qemu-system-aarch64 -avd pixel_9", "12 qemu-system-aarch64 @PIXEL_9"] {
            sandbox.runner.setEmulators(line)
            let categories = try await sandbox.scan()
            #expect(Self.lock(categories, "Phone Pixel_9") == .emulatorRunning)
            #expect(Self.lock(categories, "Phone other") == nil)
            let locks = await scanner.revalidate(items)
            #expect(items.filter { locks[$0.id] == .emulatorRunning }.map(\.name) == [.verbatim("Phone Pixel_9")])
        }
    }

    @Test func everySnapshotIsLockedWhenTheRunningEmulatorHasNoINI() async throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanup() }
        try sandbox.avd("a", image: "android-36")
        try sandbox.avd("b", image: "android-36")
        let scanner = sandbox.scanner()
        let items = Self.items(try await scanner.scan())
        sandbox.runner.setEmulators("12 qemu-system-aarch64 -avd stranger")
        #expect(Self.items(try await sandbox.scan()).map(\.lock) == [.emulatorRunning, .emulatorRunning])
        let locks = await scanner.revalidate(items)
        #expect(items.map { locks[$0.id] } == [.emulatorRunning, .emulatorRunning])
    }

    @Test func aFailingPgrepLocksEverythingThatDependsOnIt() async throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanup() }
        try Self.fill(sandbox)
        sandbox.runner.setFailing(true)
        let categories = try await sandbox.scan()
        #expect(categories.map { $0.items.first?.lock } == [.emulatorRunning, nil, .inUse, .inUse, .inUse])
    }

    /// Statuses of `pgrep` other than 1 ("nothing matched") count as running.
    @Test(arguments: [Int32(0), 2, 3])
    func gradleLocksItsCacheVersionsAndTheNDK(status: Int32) async throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanup() }
        try Self.fill(sandbox)
        sandbox.runner.setGradle(status: status)
        let categories = try await sandbox.scan()
        #expect(categories.map { $0.items.first?.lock } == [nil, nil, .inUse, .inUse, .inUse])
    }

    @Test func thePatternMatchesEveryGradleProcess() throws {
        let pattern = try Regex(AndroidScanner.gradlePattern)
        for line in ["java -cp x org.gradle.wrapper.GradleWrapperMain build",
                     "java -jar /p/gradle/wrapper/gradle-wrapper.jar assembleDebug",
                     "java -cp y org.gradle.launcher.daemon.bootstrap.GradleDaemon 9.5.0",
                     "java -cp z org.jetbrains.kotlin.daemon.KotlinCompileDaemon"] {
            #expect(line.contains(pattern))
        }
        #expect(!"java -jar app.jar".contains(pattern))
    }

    @Test func revalidateRepeatsTheChecks() async throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanup() }
        try Self.fill(sandbox)
        let scanner = sandbox.scanner()
        let items = Self.items(try await scanner.scan())
        #expect(await scanner.revalidate(items).isEmpty)

        sandbox.runner.setEmulators("12 qemu-system-aarch64 -avd a")
        sandbox.runner.setGradle(status: 0)
        var locks = await scanner.revalidate(items)
        #expect(items.map { locks[$0.id] } == [.emulatorRunning, nil, .inUse, .inUse, .inUse])

        // The free image is used now.
        sandbox.runner.setEmulators()
        sandbox.runner.setGradle(status: 1)
        try sandbox.avd("new", image: "android-35")
        locks = await scanner.revalidate(items)
        #expect(items.map { locks[$0.id] } == [nil, .inUse, nil, nil, nil])
    }

    @Test func revalidateLocksImagesWhenUseCannotBeKnownAndOrphanedSnapshots() async throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanup() }
        try Self.fill(sandbox)
        let scanner = sandbox.scanner()
        let items = Self.items(try await scanner.scan())
        try FileManager.default.removeItem(at: sandbox.url(".android/avd/a.ini"))
        try sandbox.folder(".android/avd/stray.avd")
        let locks = await scanner.revalidate(items)
        #expect(items.map { locks[$0.id] } == [.inUse, .inUse, nil, nil, nil])
    }
}
