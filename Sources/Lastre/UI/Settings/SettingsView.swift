import ComposableArchitecture
import LastreCore
import LastreFeatures
import SwiftUI

/// The Settings window (docs/DESIGN.md, "Settings").
struct SettingsView: View {
    @Bindable var store: StoreOf<SettingsFeature>

    var body: some View {
        Form {
            Section {
                openAtLogin
            } header: {
                Text("General", bundle: .lastre)
            }

            Section {
                Picker(selection: Binding(
                    get: { store.effectiveInterval },
                    set: { store.send(.sampleIntervalChanged($0)) }
                )) {
                    ForEach(SettingsFeature.State.intervals, id: \.self) { seconds in
                        Text("\(seconds) s", bundle: .lastre).tag(seconds)
                    }
                } label: {
                    Text("Sampling interval", bundle: .lastre)
                }
                .pickerStyle(.segmented)
            }

            Section {
                reposFolder
            } header: {
                Text("Repositories folder", bundle: .lastre)
            }

            Section {
                ForEach(SectionID.allCases.filter(\.isHideable)) { id in
                    Toggle(isOn: Binding(
                        get: { store.state.isVisible(id) },
                        set: { store.send(.sectionVisibilityChanged(id, isVisible: $0)) }
                    )) {
                        Text(id.title, bundle: .lastre)
                    }
                }
            } header: {
                Text("Sections", bundle: .lastre)
            }

            Section {} footer: {
                versionFooter
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .onAppear { store.send(.onAppear) }
    }

    private var versionFooter: some View {
        Group {
            if let version = AppVersion.shortVersion(from: Bundle.main.infoDictionary) {
                Text("Lastre \(version)", bundle: .lastre)
            } else {
                Text("Lastre (development build)", bundle: .lastre)
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var openAtLogin: some View {
        Toggle(isOn: Binding(
            get: { store.loginItem == .enabled || store.loginItem == .requiresApproval },
            set: { store.send(.openAtLoginToggled($0)) }
        )) {
            Text("Open at login", bundle: .lastre)
        }
        .disabled(store.loginItem == .unavailable || store.loginItem == .managedByHomebrew)

        if store.loginItem == .unavailable {
            note(Text("Only available in the packaged app.", bundle: .lastre))
        }
        if store.loginItem == .managedByHomebrew {
            note(Text("Installed with Homebrew: run `brew services start lastre` to open Lastre at login.", bundle: .lastre))
        }
        if store.loginItem == .requiresApproval {
            note(Text("Allow Lastre in System Settings.", bundle: .lastre))
            Button { store.send(.openLoginItemsTapped) } label: {
                Text("Open Login Items", bundle: .lastre)
            }
        }
        if let error = store.loginItemError {
            note(Text(verbatim: error))
        }

        if store.spotlightLauncherAvailable {
            Toggle(isOn: Binding(
                get: { store.showsInSpotlight },
                set: { store.send(.showInSpotlightToggled($0)) }
            )) {
                Text("Show in Spotlight and Launchpad", bundle: .lastre)
            }
            note(Text("Keeps a Lastre launcher in ~/Applications that opens this install.", bundle: .lastre))
            switch store.spotlightLauncherIssue {
            case .foreignApp:
                note(Text("~/Applications/Lastre.app is another app: move it away to add the launcher.", bundle: .lastre))
            case let .failed(message):
                note(Text(verbatim: message))
            case nil:
                EmptyView()
            }
        }

        Toggle(isOn: Binding(
            get: { store.showsMenuBarPercent },
            set: { store.send(.showMenuBarPercentToggled($0)) }
        )) {
            Text("Show CPU percentage in the menu bar", bundle: .lastre)
        }

        Picker(selection: Binding(
            get: { store.language },
            set: { store.send(.languageChanged($0)) }
        )) {
            ForEach(AppLanguage.allCases) { language in
                if let name = language.nativeName {
                    Text(verbatim: name).tag(language)
                } else {
                    Text("System language", bundle: .lastre).tag(language)
                }
            }
        } label: {
            Text("Language", bundle: .lastre)
        }
        .pickerStyle(.menu)
        if store.needsRestart {
            note(Text("Restart Lastre to apply the change.", bundle: .lastre))
            if AppActions.canRelaunch {
                Button { AppActions.relaunch() } label: {
                    Text("Restart now", bundle: .lastre)
                }
            }
        }
    }

    @ViewBuilder
    private var reposFolder: some View {
        LabeledContent {
            Button { store.send(.chooseReposFolderTapped) } label: {
                Text("Choose…", bundle: .lastre)
            }
        } label: {
            if let folder = store.reposFolder {
                Text(verbatim: (folder.path as NSString).abbreviatingWithTildeInPath)
                    .lineLimit(1)
                    .truncationMode(.middle)
            } else {
                Text("Not set", bundle: .lastre).foregroundStyle(.secondary)
            }
        }
        if let issue = store.folderIssue {
            Text(issue.message, bundle: .lastre)
                .font(.caption)
                .foregroundStyle(.red)
        }
    }

    private func note(_ text: Text) -> some View {
        text.font(.caption).foregroundStyle(.secondary)
    }
}

extension ReposFolderIssue {
    var message: LocalizedStringKey {
        switch self {
        case .missing: "The folder no longer exists."
        case .notDirectory: "That is not a folder."
        case .tooBroad: "That folder is too broad. Choose the one that holds your repositories."
        }
    }
}

extension SectionID {
    /// The catalog key of the section's name.
    var title: LocalizedStringKey {
        switch self {
        case .header: "Lastre"
        case .cpu: "CPU"
        case .gpu: "GPU"
        case .memory: "Memory"
        case .network: "Network"
        case .wifi: "Wi-Fi"
        case .storage: "Storage"
        case .disk: "Disk activity"
        case .battery: "Battery"
        case .topApps: "Top apps"
        case .power: "Power and temperatures"
        case .developer: "Development"
        case .claude: "Claude"
        case .codex: "Codex"
        case .footer: "Quit"
        }
    }
}
