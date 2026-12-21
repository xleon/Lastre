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
                Text("General", bundle: .module)
            }

            Section {
                Picker(selection: Binding(
                    get: { store.effectiveInterval },
                    set: { store.send(.sampleIntervalChanged($0)) }
                )) {
                    ForEach(SettingsFeature.State.intervals, id: \.self) { seconds in
                        Text("\(seconds) s", bundle: .module).tag(seconds)
                    }
                } label: {
                    Text("Sampling interval", bundle: .module)
                }
                .pickerStyle(.segmented)
            }

            Section {
                reposFolder
            } header: {
                Text("Repositories folder", bundle: .module)
            }

            Section {
                ForEach(SectionID.allCases.filter(\.isHideable)) { id in
                    Toggle(isOn: Binding(
                        get: { store.state.isVisible(id) },
                        set: { store.send(.sectionVisibilityChanged(id, isVisible: $0)) }
                    )) {
                        Text(id.title, bundle: .module)
                    }
                }
            } header: {
                Text("Sections", bundle: .module)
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
                Text("Lastre \(version)", bundle: .module)
            } else {
                Text("Lastre (development build)", bundle: .module)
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
            Text("Open at login", bundle: .module)
        }
        .disabled(store.loginItem == .unavailable || store.loginItem == .managedByHomebrew)

        if store.loginItem == .unavailable {
            note(Text("Only available in the packaged app.", bundle: .module))
        }
        if store.loginItem == .managedByHomebrew {
            note(Text("Installed with Homebrew: run `brew services start lastre` to open Lastre at login.", bundle: .module))
        }
        if store.loginItem == .requiresApproval {
            note(Text("Allow Lastre in System Settings.", bundle: .module))
            Button { store.send(.openLoginItemsTapped) } label: {
                Text("Open Login Items", bundle: .module)
            }
        }
        if let error = store.loginItemError {
            note(Text(verbatim: error))
        }

        Picker(selection: Binding(
            get: { store.language },
            set: { store.send(.languageChanged($0)) }
        )) {
            ForEach(AppLanguage.allCases) { language in
                if let name = language.nativeName {
                    Text(verbatim: name).tag(language)
                } else {
                    Text("System language", bundle: .module).tag(language)
                }
            }
        } label: {
            Text("Language", bundle: .module)
        }
        .pickerStyle(.menu)
        if store.needsRestart {
            note(Text("Restart Lastre to apply the change.", bundle: .module))
            if AppActions.canRelaunch {
                Button { AppActions.relaunch() } label: {
                    Text("Restart now", bundle: .module)
                }
            }
        }
    }

    @ViewBuilder
    private var reposFolder: some View {
        LabeledContent {
            Button { store.send(.chooseReposFolderTapped) } label: {
                Text("Choose…", bundle: .module)
            }
        } label: {
            if let folder = store.reposFolder {
                Text(verbatim: (folder.path as NSString).abbreviatingWithTildeInPath)
                    .lineLimit(1)
                    .truncationMode(.middle)
            } else {
                Text("Not set", bundle: .module).foregroundStyle(.secondary)
            }
        }
        if let issue = store.folderIssue {
            Text(issue.message, bundle: .module)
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
        case .batteryThermal: "Battery and temperature"
        case .topApps: "Top apps"
        case .power: "Power and temperatures"
        case .developer: "Development"
        case .claude: "Claude"
        case .codex: "Codex"
        case .footer: "Quit"
        }
    }
}
