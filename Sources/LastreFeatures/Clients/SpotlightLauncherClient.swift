import ComposableArchitecture
import CoreServices
import Foundation
import LastreCore

/// The `~/Applications/Lastre.app` launcher of a Homebrew install, over `SpotlightLauncher`.
public struct SpotlightLauncherClient: Sendable {
    /// Whether this app can have a launcher: only a Homebrew install, which isn't in an
    /// Applications folder and has a stable `opt` path to open.
    public var isAvailable: @Sendable () -> Bool
    public var isInstalled: @Sendable () -> Bool
    public var install: @Sendable () throws -> Void
    public var remove: @Sendable () throws -> Void

    public init(
        isAvailable: @escaping @Sendable () -> Bool,
        isInstalled: @escaping @Sendable () -> Bool,
        install: @escaping @Sendable () throws -> Void,
        remove: @escaping @Sendable () throws -> Void
    ) {
        self.isAvailable = isAvailable
        self.isInstalled = isInstalled
        self.install = install
        self.remove = remove
    }
}

extension SpotlightLauncherClient: DependencyKey {
    public static var liveValue: SpotlightLauncherClient {
        let launcher = SpotlightLauncher(
            applicationsFolder: FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Applications", isDirectory: true))
        let target = SpotlightLauncher.optPath(forBundlePath: Bundle.main.bundlePath)
        let icon = Bundle.main.url(forResource: "AppIcon", withExtension: "icns")
        return SpotlightLauncherClient(
            isAvailable: { target != nil && icon != nil },
            isInstalled: { launcher.status() == .installed },
            install: {
                guard let target, let icon else { return }
                try launcher.install(target: target, icon: icon)
                // Tell Launch Services (and so Spotlight) about it now, not at the next scan.
                LSRegisterURL(launcher.url as CFURL, true)
            },
            remove: { try launcher.remove() }
        )
    }

    public static let testValue = SpotlightLauncherClient(
        isAvailable: unimplemented("SpotlightLauncherClient.isAvailable", placeholder: false),
        isInstalled: unimplemented("SpotlightLauncherClient.isInstalled", placeholder: false),
        install: unimplemented("SpotlightLauncherClient.install"),
        remove: unimplemented("SpotlightLauncherClient.remove")
    )
}

extension DependencyValues {
    public var spotlightLauncher: SpotlightLauncherClient {
        get { self[SpotlightLauncherClient.self] }
        set { self[SpotlightLauncherClient.self] = newValue }
    }
}
