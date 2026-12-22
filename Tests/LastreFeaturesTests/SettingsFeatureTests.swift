import ComposableArchitecture
import Foundation
import LastreCore
import Testing
@testable import LastreFeatures

@MainActor
@Suite struct SettingsFeatureTests {
    private func makeStore(
        defaults: UserDefaults = makeDefaults(),
        configure: (inout DependencyValues) -> Void = { _ in }
    ) -> TestStoreOf<SettingsFeature> {
        let state = withDependencies { $0.defaultAppStorage = defaults } operation: { SettingsFeature.State() }
        return TestStore(initialState: state) {
            SettingsFeature()
        } withDependencies: {
            $0.defaultAppStorage = defaults
            $0.language.current = { .system }
            $0.spotlightLauncher.isAvailable = { false }
            configure(&$0)
        }
    }

    private func temporaryFolder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("lastre-settings-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func launchLanguageIsRememberedAtLaunch() async {
        let store = makeStore {
            $0.language.current = { .ja }
            $0.folderPicker = FolderPickerClient { _ in nil }
        }
        await store.send(.didFinishLaunching) {
            $0.language = .ja
            $0.launchLanguage = .ja
            $0.$reposFolderPrompted.withLock { $0 = true }
        }
        await store.receive(\.reposFolderChosen)
        #expect(!store.state.needsRestart)
    }

    @Test func changingTheLanguageNeedsARestartUntilItIsBack() async {
        let saved = LockIsolated<[AppLanguage]>([])
        let store = makeStore { $0.language.set = { lang in saved.withValue { $0.append(lang) } } }

        await store.send(.languageChanged(.es)) { $0.language = .es }
        #expect(store.state.needsRestart)
        await store.send(.languageChanged(.system)) { $0.language = .system }
        #expect(!store.state.needsRestart)
        #expect(saved.value == [.es, .system])
    }

    @Test func onAppearPicksUpAnExternalLanguageChange() async {
        let store = makeStore {
            $0.language.current = { .de }
            $0.loginItem.status = { .disabled }
        }
        await store.send(.onAppear) { $0.language = .de }
        #expect(store.state.launchLanguage == .system)
        #expect(store.state.needsRestart)
    }

    @Test func firstLaunchAsksOnceAndStoresAValidFolder() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let asked = LockIsolated(0)
        let store = makeStore { $0.folderPicker = FolderPickerClient { _ in
            asked.withValue { $0 += 1 }
            return folder
        } }

        await store.send(.didFinishLaunching) { $0.$reposFolderPrompted.withLock { $0 = true } }
        await store.receive(\.reposFolderChosen) { $0.$reposFolder.withLock { $0 = folder.standardizedFileURL } }
        #expect(asked.value == 1)

        // A second launch doesn't ask again.
        await store.send(.didFinishLaunching)
        #expect(asked.value == 1)
    }

    @Test func cancellingStoresNothingAndDoesNotAskAgain() async {
        let asked = LockIsolated(0)
        let store = makeStore { $0.folderPicker = FolderPickerClient { _ in
            asked.withValue { $0 += 1 }
            return nil
        } }

        await store.send(.didFinishLaunching) { $0.$reposFolderPrompted.withLock { $0 = true } }
        await store.receive(\.reposFolderChosen)
        #expect(store.state.reposFolder == nil)

        await store.send(.didFinishLaunching)
        #expect(asked.value == 1)
    }

    @Test func anInvalidFolderIsNotStored() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = makeStore()
        await store.send(.reposFolderChosen(folder)) { $0.$reposFolder.withLock { $0 = folder.standardizedFileURL } }

        await store.send(.reposFolderChosen(URL(filePath: "/"))) { $0.folderIssue = .tooBroad }
        #expect(store.state.reposFolder == folder.standardizedFileURL)

        await store.send(.reposFolderChosen(folder.appendingPathComponent("nope"))) { $0.folderIssue = .missing }
        await store.send(.reposFolderChosen(folder)) { $0.folderIssue = nil }
    }

    @Test func chooseStartsFromTheCurrentFolder() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let start = LockIsolated<URL?>(nil)
        let store = makeStore { $0.folderPicker = FolderPickerClient { current in
            start.setValue(current)
            return nil
        } }
        await store.send(.reposFolderChosen(folder)) { $0.$reposFolder.withLock { $0 = folder.standardizedFileURL } }
        await store.send(.chooseReposFolderTapped)
        await store.receive(\.reposFolderChosen)
        #expect(start.value == folder.standardizedFileURL)
    }

    @Test func theMenuBarPercentageIsShownByDefaultAndPersisted() async {
        let defaults = makeDefaults()
        let store = makeStore(defaults: defaults)
        #expect(store.state.showsMenuBarPercent)
        await store.send(.showMenuBarPercentToggled(false)) { $0.$showsMenuBarPercent.withLock { $0 = false } }
        #expect(defaults.object(forKey: "showsMenuBarPercent") as? Bool == false)
    }

    @Test func intervalAndSectionVisibilityArePersisted() async {
        let defaults = makeDefaults()
        let store = makeStore(defaults: defaults)
        #expect(store.state.effectiveInterval == 2)

        await store.send(.sampleIntervalChanged(5)) { $0.$sampleInterval.withLock { $0 = 5 } }
        await store.send(.sampleIntervalChanged(3))  // not one of 1, 2, 5: ignored
        await store.send(.sectionVisibilityChanged(.gpu, isVisible: false)) {
            $0.$hiddenSections.withLock { $0 = ["gpu"] }
        }
        await store.send(.sectionVisibilityChanged(.header, isVisible: false))  // can't be hidden
        #expect(!store.state.isVisible(.gpu))
        #expect(store.state.isVisible(.header))
        #expect(defaults.integer(forKey: "sampleInterval") == 5)

        await store.send(.sectionVisibilityChanged(.gpu, isVisible: true)) {
            $0.$hiddenSections.withLock { $0 = [] }
        }
    }

    @Test func aCorruptStoredIntervalCountsAsTheDefault() {
        let defaults = makeDefaults()
        defaults.set(7, forKey: "sampleInterval")
        let state = withDependencies { $0.defaultAppStorage = defaults } operation: { SettingsFeature.State() }
        #expect(state.effectiveInterval == 2)
    }

    @Test func aStoredOneSecondIntervalIsKept() {
        let defaults = makeDefaults()
        defaults.set(1, forKey: "sampleInterval")
        let state = withDependencies { $0.defaultAppStorage = defaults } operation: { SettingsFeature.State() }
        #expect(state.effectiveInterval == 1)
    }

    private struct LoginError: LocalizedError {
        var errorDescription: String? { "boom" }
    }

    @Test func theLoginToggleRegistersAndShowsItsError() async {
        let registered = LockIsolated(false)
        let fail = LockIsolated(false)
        let store = makeStore { $0.loginItem = LoginItemClient(
            status: { registered.value ? .enabled : .disabled },
            register: {
                if fail.value { throw LoginError() }
                registered.setValue(true)
            },
            unregister: { registered.setValue(false) },
            openSystemSettings: {}
        ) }

        await store.send(.openAtLoginToggled(true)) { $0.loginItem = .enabled }
        await store.send(.openAtLoginToggled(false)) { $0.loginItem = .disabled }

        fail.setValue(true)
        await store.send(.openAtLoginToggled(true)) { $0.loginItemError = "boom" }
        await store.send(.onAppear) { $0.loginItemError = nil }
    }

    @Test func requiresApprovalOffersTheLoginItemsPane() async {
        let opened = LockIsolated(false)
        let store = makeStore { $0.loginItem = LoginItemClient(
            status: { .requiresApproval },
            register: {},
            unregister: {},
            openSystemSettings: { opened.setValue(true) }
        ) }
        await store.send(.onAppear) { $0.loginItem = .requiresApproval }
        await store.send(.openLoginItemsTapped)
        #expect(opened.value)
    }

    @Test func homebrewInstallReportsThatBrewServicesManagesLogin() async {
        let store = makeStore { $0.loginItem = LoginItemClient(
            status: { .managedByHomebrew },
            register: {},
            unregister: {},
            openSystemSettings: {}
        ) }
        await store.send(.onAppear) { $0.loginItem = .managedByHomebrew }
    }

    // MARK: Spotlight launcher

    /// A launcher client over an in-memory flag, recording each call.
    private func launcher(
        installed: Bool, calls: LockIsolated<[String]>, failure: (any Error)? = nil
    ) -> SpotlightLauncherClient {
        let isInstalled = LockIsolated(installed)
        return SpotlightLauncherClient(
            isAvailable: { true },
            isInstalled: { isInstalled.value },
            install: {
                calls.withValue { $0.append("install") }
                if let failure { throw failure }
                isInstalled.setValue(true)
            },
            remove: {
                calls.withValue { $0.append("remove") }
                isInstalled.setValue(false)
            }
        )
    }

    /// A store whose first launch has already asked for the repositories folder.
    private func launchedStore(_ launcher: SpotlightLauncherClient, showsInSpotlight: Bool = true) -> TestStoreOf<SettingsFeature> {
        let defaults = makeDefaults()
        defaults.set(true, forKey: "reposFolderPrompted")
        defaults.set(showsInSpotlight, forKey: "showsInSpotlight")
        return makeStore(defaults: defaults) { $0.spotlightLauncher = launcher }
    }

    @Test func launchMakesTheMissingLauncher() async {
        let calls = LockIsolated<[String]>([])
        let store = launchedStore(launcher(installed: false, calls: calls))
        await store.send(.didFinishLaunching) { $0.spotlightLauncherAvailable = true }
        #expect(calls.value == ["install"])
    }

    @Test func launchLeavesAnExistingLauncherAlone() async {
        let calls = LockIsolated<[String]>([])
        let store = launchedStore(launcher(installed: true, calls: calls))
        await store.send(.didFinishLaunching) { $0.spotlightLauncherAvailable = true }
        #expect(calls.value.isEmpty)
    }

    @Test func launchDoesNotRemakeALauncherSwitchedOff() async {
        let calls = LockIsolated<[String]>([])
        let store = launchedStore(launcher(installed: false, calls: calls), showsInSpotlight: false)
        await store.send(.didFinishLaunching) { $0.spotlightLauncherAvailable = true }
        #expect(calls.value.isEmpty)
    }

    @Test func noLauncherOutsideHomebrew() async {
        let defaults = makeDefaults()
        defaults.set(true, forKey: "reposFolderPrompted")
        // Not available: install and isInstalled stay unimplemented and would fail the test if called.
        let store = makeStore(defaults: defaults)
        await store.send(.didFinishLaunching)
    }

    @Test func togglingRemovesAndMakesTheLauncher() async {
        let calls = LockIsolated<[String]>([])
        let store = launchedStore(launcher(installed: true, calls: calls))
        await store.send(.showInSpotlightToggled(false)) { $0.$showsInSpotlight.withLock { $0 = false } }
        await store.send(.showInSpotlightToggled(true)) { $0.$showsInSpotlight.withLock { $0 = true } }
        #expect(calls.value == ["remove", "install"])
    }

    @Test func anotherAppAtTheLaunchersPathIsReported() async {
        let calls = LockIsolated<[String]>([])
        let store = launchedStore(launcher(installed: false, calls: calls, failure: SpotlightLauncher.Failure.foreignBundle))
        await store.send(.didFinishLaunching) {
            $0.spotlightLauncherAvailable = true
            $0.spotlightLauncherIssue = .foreignApp
        }
    }

}
