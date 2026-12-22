import ComposableArchitecture
import Foundation

/// The values a user can change in Settings, kept in `UserDefaults`.
extension SharedReaderKey where Self == AppStorageKey<URL?> {
    /// The folder that holds the user's git repositories. Unset until the user picks one.
    public static var reposFolder: Self { appStorage("reposFolder") }
}

extension SharedReaderKey where Self == AppStorageKey<Bool>.Default {
    /// Whether the first-launch folder picker has already been shown.
    public static var reposFolderPrompted: Self { Self[.appStorage("reposFolderPrompted"), default: false] }
}

extension SharedReaderKey where Self == AppStorageKey<Bool>.Default {
    /// Whether a Homebrew install keeps a launcher in `~/Applications` for Spotlight and Launchpad.
    public static var showsInSpotlight: Self { Self[.appStorage("showsInSpotlight"), default: true] }
}

extension SharedReaderKey where Self == AppStorageKey<Bool>.Default {
    /// Whether the menu bar item shows the CPU percentage next to the symbol. Off by default: with it
    /// on, the CPU is also sampled while the popover is closed.
    public static var showsMenuBarPercent: Self { Self[.appStorage("showsMenuBarPercent"), default: false] }
}

extension SharedReaderKey where Self == AppStorageKey<Int>.Default {
    /// Seconds between samples while the popover is open: 1, 2 or 5.
    public static var sampleInterval: Self { Self[.appStorage("sampleInterval"), default: SettingsFeature.State.defaultInterval] }
}

extension SharedReaderKey where Self == AppStorageKey<[String]>.Default {
    /// Raw values of the `SectionID`s the user has hidden.
    public static var hiddenSections: Self { Self[.appStorage("hiddenSections"), default: []] }
}
