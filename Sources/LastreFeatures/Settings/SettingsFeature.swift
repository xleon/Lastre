import ComposableArchitecture
import Foundation
import LastreCore

/// The Settings window: open at login, language, sampling interval, repositories folder and visible sections.
@Reducer
public struct SettingsFeature {
    @ObservableState
    public struct State: Equatable {
        @Shared(.reposFolder) public var reposFolder: URL?
        @Shared(.reposFolderPrompted) public var reposFolderPrompted: Bool
        @Shared(.sampleInterval) public var sampleInterval: Int
        @Shared(.hiddenSections) public var hiddenSections: [String]

        public internal(set) var loginItem: LoginItemStatus = .disabled
        public internal(set) var loginItemError: String?
        public internal(set) var folderIssue: ReposFolderIssue?
        public internal(set) var language: AppLanguage = .system
        /// The language the app started with; a different `language` applies on the next launch.
        public internal(set) var launchLanguage: AppLanguage = .system

        public var needsRestart: Bool { language != launchLanguage }

        public init() {}

        public static let intervals = [1, 2, 5]

        /// The interval used when none was picked in Settings.
        public static let defaultInterval = 2

        /// The interval in use: a stored value outside {1, 2, 5} counts as the default.
        public var effectiveInterval: Int { Self.intervals.contains(sampleInterval) ? sampleInterval : Self.defaultInterval }

        public func isVisible(_ section: SectionID) -> Bool {
            !section.isHideable || !hiddenSections.contains(section.rawValue)
        }
    }

    public enum Action: Equatable {
        case didFinishLaunching
        case onAppear
        case openAtLoginToggled(Bool)
        case openLoginItemsTapped
        case languageChanged(AppLanguage)
        case sampleIntervalChanged(Int)
        case sectionVisibilityChanged(SectionID, isVisible: Bool)
        case chooseReposFolderTapped
        case reposFolderChosen(URL?)
    }

    @Dependency(\.loginItem) var loginItem
    @Dependency(\.folderPicker) var folderPicker
    @Dependency(\.language) var language

    public init() {}

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .didFinishLaunching:
                let current = language.current()
                state.language = current
                state.launchLanguage = current
                guard state.reposFolder == nil, !state.reposFolderPrompted else { return .none }
                state.$reposFolderPrompted.withLock { $0 = true }
                return pickFolder(current: nil)

            case .onAppear:
                state.language = language.current()
                state.loginItem = loginItem.status()
                state.loginItemError = nil
                if let folder = state.reposFolder {
                    state.folderIssue = ReposFolderValidator.validate(folder)
                }
                return .none

            case let .openAtLoginToggled(isOn):
                do {
                    if isOn { try loginItem.register() } else { try loginItem.unregister() }
                    state.loginItemError = nil
                } catch {
                    state.loginItemError = error.localizedDescription
                }
                state.loginItem = loginItem.status()
                return .none

            case .openLoginItemsTapped:
                loginItem.openSystemSettings()
                return .none

            case let .languageChanged(lang):
                language.set(lang)
                state.language = lang
                return .none

            case let .sampleIntervalChanged(seconds):
                guard State.intervals.contains(seconds) else { return .none }
                state.$sampleInterval.withLock { $0 = seconds }
                return .none

            case let .sectionVisibilityChanged(section, isVisible):
                guard section.isHideable else { return .none }
                state.$hiddenSections.withLock { hidden in
                    hidden.removeAll { $0 == section.rawValue }
                    if !isVisible { hidden.append(section.rawValue) }
                }
                return .none

            case .chooseReposFolderTapped:
                return pickFolder(current: state.reposFolder)

            case let .reposFolderChosen(url):
                guard let url else { return .none }
                if let issue = ReposFolderValidator.validate(url) {
                    state.folderIssue = issue
                } else {
                    state.folderIssue = nil
                    state.$reposFolder.withLock { $0 = url.standardizedFileURL }
                }
                return .none
            }
        }
    }

    private func pickFolder(current: URL?) -> Effect<Action> {
        let folderPicker = folderPicker
        return .run { send in
            await send(.reposFolderChosen(folderPicker.choose(current)))
        }
    }
}
