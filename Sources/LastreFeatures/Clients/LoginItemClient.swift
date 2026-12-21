import ComposableArchitecture
import LastreCore
import ServiceManagement

/// Whether Lastre is registered to open at login.
public enum LoginItemStatus: Equatable, Sendable {
    case enabled
    case disabled
    /// Registered, but the user still has to allow it in System Settings.
    case requiresApproval
    /// Not running from an app bundle (`swift run`), so it can't be registered.
    case unavailable
    /// Installed with Homebrew: `brew services start lastre` opens it at login instead, because the app's
    /// own login item would point at the versioned Cellar path, which `brew upgrade` removes.
    case managedByHomebrew
}

/// Opens Lastre at login, over `SMAppService.mainApp`.
public struct LoginItemClient: Sendable {
    public var status: @Sendable () -> LoginItemStatus
    public var register: @Sendable () throws -> Void
    public var unregister: @Sendable () throws -> Void
    public var openSystemSettings: @Sendable () -> Void

    public init(
        status: @escaping @Sendable () -> LoginItemStatus,
        register: @escaping @Sendable () throws -> Void,
        unregister: @escaping @Sendable () throws -> Void,
        openSystemSettings: @escaping @Sendable () -> Void
    ) {
        self.status = status
        self.register = register
        self.unregister = unregister
        self.openSystemSettings = openSystemSettings
    }
}

extension LoginItemClient: DependencyKey {
    public static let liveValue = LoginItemClient(
        status: {
            guard Bundle.main.bundleIdentifier != nil else { return .unavailable }
            if HomebrewInstall.contains(bundlePath: Bundle.main.bundlePath) { return .managedByHomebrew }
            switch SMAppService.mainApp.status {
            case .enabled: return .enabled
            case .requiresApproval: return .requiresApproval
            case .notRegistered, .notFound: return .disabled
            @unknown default: return .disabled
            }
        },
        register: { try SMAppService.mainApp.register() },
        unregister: { try SMAppService.mainApp.unregister() },
        openSystemSettings: { SMAppService.openSystemSettingsLoginItems() }
    )

    public static let testValue = LoginItemClient(
        status: unimplemented("LoginItemClient.status", placeholder: .disabled),
        register: unimplemented("LoginItemClient.register"),
        unregister: unimplemented("LoginItemClient.unregister"),
        openSystemSettings: unimplemented("LoginItemClient.openSystemSettings")
    )
}

extension DependencyValues {
    public var loginItem: LoginItemClient {
        get { self[LoginItemClient.self] }
        set { self[LoginItemClient.self] = newValue }
    }
}
