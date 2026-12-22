import Foundation

/// The commands package managers clean their own caches with. A closed list on purpose: a cleanup
/// action names one of these and never carries an executable, arguments or paths, so nothing stored
/// in the scan cache can decide what runs. The binary is located right before running it.
public enum ToolCommand: String, Codable, Sendable, Hashable, CaseIterable {
    case uvCacheClean
    case npmCacheClean
    case brewCleanup
    case pubCacheClean
    case bunCacheRemove

    public var binary: String {
        switch self {
        case .uvCacheClean: "uv"
        case .npmCacheClean: "npm"
        case .brewCleanup: "brew"
        case .pubCacheClean: "dart"
        case .bunCacheRemove: "bun"
        }
    }

    var arguments: [String] {
        switch self {
        case .uvCacheClean: ["cache", "clean"]
        case .npmCacheClean: ["cache", "clean", "--force"]
        case .brewCleanup: ["cleanup"]
        case .pubCacheClean: ["pub", "cache", "clean", "--force"]
        case .bunCacheRemove: ["pm", "cache", "rm"]
        }
    }

    /// Pins the cache the command acts on to the folder that was measured, whatever the user's
    /// environment or configuration says.
    func environment(home: URL) -> [String] {
        let home = home.path
        return switch self {
        case .uvCacheClean: ["UV_CACHE_DIR=\(home)/.cache/uv", "UV_LOCK_TIMEOUT=10"]
        case .npmCacheClean: ["npm_config_cache=\(home)/.npm"]
        // Without the first one, `brew cleanup` also uninstalls unused dependencies.
        case .brewCleanup: ["HOMEBREW_NO_AUTOREMOVE=1", "HOMEBREW_NO_AUTO_UPDATE=1"]
        case .pubCacheClean: ["PUB_CACHE=\(home)/.pub-cache"]
        case .bunCacheRemove: ["BUN_INSTALL_CACHE_DIR=\(home)/.bun/install/cache"]
        }
    }

    var timeout: Duration {
        self == .brewCleanup ? .seconds(600) : .seconds(300)
    }

    /// `bun pm` refuses to run in a folder without a `package.json`, and the app's working folder
    /// has none.
    var needsProject: Bool { self == .bunCacheRemove }

    /// Where the binary usually is. If it's in none of them, the login shell is asked.
    func candidates(home: URL) -> [String] {
        let home = home.path
        let extra: [String] = switch self {
        case .uvCacheClean: ["\(home)/.cargo/bin"]
        case .bunCacheRemove: ["\(home)/.bun/bin"]
        case .pubCacheClean: ["\(home)/flutter/bin", "\(home)/development/flutter/bin"]
        case .npmCacheClean, .brewCleanup: []
        }
        return (["/opt/homebrew/bin", "/usr/local/bin", "\(home)/.local/bin"] + extra).map { "\($0)/\(binary)" }
    }

    /// The arguments for `/usr/bin/env`. The binary's folder goes first in the `PATH`, so `npm` finds
    /// its `node`.
    public func invocation(executable: URL, home: URL, extraArguments: [String] = []) -> [String] {
        let path = "PATH=\(executable.deletingLastPathComponent().path):/usr/bin:/bin:/usr/sbin:/sbin"
        return [path] + environment(home: home) + [executable.path] + arguments + extraArguments
    }

    /// Finds the binary. Blocking: it may start a login shell.
    public static func locate(_ command: ToolCommand, home: URL) -> URL? {
        BinaryLocator(name: command.binary, candidates: command.candidates(home: home)).locate()
    }

    /// Runs `locate` on a GCD queue, so a slow login shell doesn't hold a thread of the cooperative pool.
    static func offPool(
        _ command: ToolCommand, _ locate: @escaping @Sendable (ToolCommand) -> URL?
    ) async -> URL? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async { continuation.resume(returning: locate(command)) }
        }
    }
}
