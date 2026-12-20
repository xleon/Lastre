import Foundation
import Testing
@testable import LastreCore

@Suite struct DerivedDataScannerTests {
    struct Tree {
        let home: URL
        var derivedData: URL { home.appending(path: "Library/Developer/Xcode/DerivedData") }

        init() throws {
            home = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
            try FileManager.default.createDirectory(at: derivedData, withIntermediateDirectories: true)
        }

        func remove() { try? FileManager.default.removeItem(at: home) }

        func fill(_ folder: URL, _ bytes: Int) throws {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if bytes > 0 { try Data(repeating: 1, count: bytes).write(to: folder.appending(path: "blob")) }
        }

        /// A DerivedData folder with an `info.plist` (`plist` nil: none) and `bytes` of build products.
        @discardableResult
        func project(_ name: String, plist: Data?, bytes: Int = DerivedDataScannerTests.big) throws -> URL {
            let folder = derivedData.appending(path: name)
            try fill(folder, bytes)
            if let plist { try plist.write(to: folder.appending(path: "info.plist")) }
            return folder
        }
    }

    static let big = 200_000

    static func plist(_ workspace: String, accessed: Date? = nil) -> Data {
        var dictionary: [String: Any] = ["WorkspacePath": workspace]
        if let accessed { dictionary["LastAccessedDate"] = accessed }
        return try! PropertyListSerialization.data(fromPropertyList: dictionary, format: .xml, options: 0)
    }

    /// A threshold in KB instead of MB, and the file system and volumes the test says.
    func scanner(
        _ tree: Tree, existing: Set<String> = [], unmounted: Set<String> = []
    ) -> DerivedDataScanner {
        DerivedDataScanner(
            home: tree.home, fileExists: { existing.contains($0) }, volumeMounted: { !unmounted.contains($0) },
            minItemBytes: 100_000)
    }

    /// Paths without the `/private` prefix the enumerator adds to the temporary folder.
    static func path(_ url: URL) -> String {
        url.path.hasPrefix("/private/") ? String(url.path.dropFirst("/private".count)) : url.path
    }

    static func text(_ actions: [CleanupAction]) -> [String] {
        actions.map {
            switch $0 {
            case let .emptyDirectory(url): "empty " + path(url)
            case let .removeDirectory(url): "remove " + path(url)
            default: "other"
            }
        }
    }

    // MARK: Info

    @Test func parsesTheWorkspaceAndTheLastAccessDate() {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let info = DerivedDataInfo.parse(Self.plist("/Users/me/Projects/Runner.xcworkspace", accessed: date))
        #expect(info == DerivedDataInfo(workspace: URL(filePath: "/Users/me/Projects/Runner.xcworkspace"), lastAccessed: date))
        #expect(DerivedDataInfo.parse(Self.plist("/a/b.xcodeproj"))?.lastAccessed == nil)
    }

    @Test func aCorruptPlistOrOneWithoutAWorkspaceIsNil() throws {
        #expect(DerivedDataInfo.parse(Data("not a plist".utf8)) == nil)
        let empty = try PropertyListSerialization.data(fromPropertyList: ["Other": 1], format: .xml, options: 0)
        #expect(DerivedDataInfo.parse(empty) == nil)
    }

    // MARK: Scan

    @Test func splitsOrphanedFromLiveFoldersAndSkipsWhatItCantRead() async throws {
        let tree = try Tree()
        defer { tree.remove() }
        let live = "/Users/me/Projects/Live App/Live App.xcodeproj"
        let gone = tree.home.appending(path: "Projects/Gone/Gone.xcworkspace").path
        let lastUse = Date(timeIntervalSince1970: (Date.now.timeIntervalSince1970 - 5 * 86_400).rounded())
        let liveFolder = try tree.project("Live-abc", plist: Self.plist(live, accessed: lastUse))
        let goneFolder = try tree.project("Gone-def", plist: Self.plist(gone))
        try tree.project("NoPlist-ghi", plist: nil)
        try tree.project("Corrupt-jkl", plist: Data("junk".utf8))

        let categories = try await scanner(tree, existing: [live]).scan()

        #expect(categories.map(\.id) == ["orphan_dd", "live_dd"])
        let orphan = try #require(categories[0].items.first)
        #expect(categories[0].isSafe && !categories[0].xcodeSensitive && categories[0].items.count == 1)
        #expect(orphan.id == "dd.orphan.Gone-def")
        #expect(orphan.name == .verbatim("Gone"))
        #expect(orphan.detail == ["~/Projects/Gone"])
        #expect(orphan.date == nil && orphan.lock == nil)
        #expect(Self.text(orphan.actions) == ["remove " + Self.path(goneFolder)])

        let item = try #require(categories[1].items.first)
        #expect(!categories[1].isSafe && categories[1].xcodeSensitive && categories[1].items.count == 1)
        #expect(item.id == "dd.live.Live-abc")
        #expect(item.name == .verbatim("Live App"))
        #expect(item.detail == ["/Users/me/Projects/Live App"])
        #expect(item.date == lastUse)
        #expect(Self.text(item.actions) == ["remove " + Self.path(liveFolder)])
        #expect(categories[1].defaultSelection.isEmpty)
    }

    @Test func aLiveFolderWithoutAccessDateFallsBackToItsModificationDate() async throws {
        let tree = try Tree()
        defer { tree.remove() }
        let workspace = "/Users/me/App.xcodeproj"
        let folder = try tree.project("App-abc", plist: Self.plist(workspace))
        let modified = Date(timeIntervalSinceNow: -30 * 86_400)
        try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: folder.path)

        let item = try #require(try await scanner(tree, existing: [workspace]).scan().first?.items.first)

        let date = try #require(item.date)
        #expect(abs(date.timeIntervalSince(modified)) < 1)
    }

    @Test func aWorkspaceOnAnUnmountedVolumeIsLiveNotOrphaned() async throws {
        let tree = try Tree()
        defer { tree.remove() }
        let workspace = "/Volumes/External/App.xcodeproj"
        try tree.project("App-abc", plist: Self.plist(workspace))

        let categories = try await scanner(tree, unmounted: [workspace]).scan()

        #expect(categories.map(\.id) == ["live_dd"])
    }

    @Test func foldersBelowTheThresholdAreLeftOut() async throws {
        let tree = try Tree()
        defer { tree.remove() }
        try tree.project("Small-abc", plist: Self.plist("/gone/App.xcodeproj"), bytes: 1_000)

        #expect(try await scanner(tree).scan().isEmpty)
    }

    @Test func offersTheSixCachesInTheScriptsOrder() async throws {
        let tree = try Tree()
        defer { tree.remove() }
        let developer = tree.home.appending(path: "Library/Developer/Xcode")
        let caches = tree.home.appending(path: "Library/Caches")
        let folders = [
            tree.derivedData.appending(path: "ModuleCache.noindex"),
            tree.derivedData.appending(path: "SDKExplicitPrecompiledModules"),
            tree.derivedData.appending(path: "CompilationCache.noindex"),
            developer.appending(path: "DocumentationCache"),
            caches.appending(path: "org.carthage.CarthageKit/DerivedData"),
            caches.appending(path: "org.swift.swiftpm"),
        ]
        for folder in folders { try tree.fill(folder, Self.big) }

        let categories = try await scanner(tree).scan()

        #expect(categories.map(\.id) == ["caches"])
        let category = categories[0]
        #expect(category.isSafe && category.xcodeSensitive)
        #expect(category.items.map(\.name) == [
            .localized(key: "Xcode module cache", count: nil),
            .localized(key: "Xcode explicit module cache", count: nil),
            .localized(key: "Xcode compilation cache", count: nil),
            .localized(key: "Xcode documentation cache", count: nil),
            .localized(key: "Carthage build output", count: nil),
            .localized(key: "SwiftPM package cache", count: nil),
        ])
        #expect(category.items.map { Self.text($0.actions) } == folders.map { ["empty " + Self.path($0)] })
        // The caches have no `info.plist`, so they aren't also counted as DerivedData projects.
        #expect(category.items.allSatisfy { $0.lock == nil })
    }

    @Test func absentOrSmallCachesAreLeftOut() async throws {
        let tree = try Tree()
        defer { tree.remove() }
        try tree.fill(tree.derivedData.appending(path: "SDKExplicitPrecompiledModules"), Self.big)
        try tree.fill(tree.derivedData.appending(path: "CompilationCache.noindex"), 28)

        let items = try #require(try await scanner(tree).scan().first?.items)

        #expect(items.map(\.id) == ["dd.cache.explicitModules"])
    }

    @Test func aMissingDerivedDataFolderScansToNothing() async throws {
        let tree = try Tree()
        defer { tree.remove() }
        try FileManager.default.removeItem(at: tree.derivedData)

        #expect(try await scanner(tree).scan().isEmpty)
    }

    // MARK: Revalidation

    @Test func anOrphanWhoseProjectCameBackIsLocked() async throws {
        let tree = try Tree()
        defer { tree.remove() }
        let workspace = "/Users/me/Back.xcodeproj"
        try tree.project("Back-abc", plist: Self.plist(workspace))
        let orphans = try #require(try await scanner(tree).scan().first?.items)
        #expect(orphans.map(\.id) == ["dd.orphan.Back-abc"])

        let now = scanner(tree, existing: [workspace])
        #expect(await now.revalidate(orphans) == ["dd.orphan.Back-abc": .inUse])
        #expect(await scanner(tree).revalidate(orphans).isEmpty)
    }

    @Test func revalidatingAFolderThatIsGoneLocksNothing() async throws {
        let tree = try Tree()
        defer { tree.remove() }
        let folder = try tree.project("Gone-abc", plist: Self.plist("/gone/App.xcodeproj"))
        let items = try #require(try await scanner(tree).scan().first?.items)
        try FileManager.default.removeItem(at: folder)

        #expect(await scanner(tree).revalidate(items).isEmpty)
    }
}
