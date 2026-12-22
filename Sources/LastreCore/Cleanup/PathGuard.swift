import Foundation

/// The allowlist every deletion is checked against. The roots are the exact paths the script
/// (`dev-disk-cleanup.sh`) touches and those `docs/DESIGN.md` specifies (the Android and Gradle shapes
/// are in `AndroidPaths`); anything else throws. Symlinks and `..` are resolved before comparing, so a
/// link inside a root that points outside it is rejected.
public struct PathGuard: Sendable {
    public enum Violation: Error, Equatable, Sendable {
        case outsideAllowlist(String)
        case notStrictlyBelowRoot(String)
        case notAllowed(String)
        /// A worktree removal while no usable repositories folder is set in Settings.
        case reposFolderUnavailable
    }

    private let roots: [URL]
    private let home: URL
    private let reposFolder: @Sendable () -> URL?

    /// `reposFolder` returns the repositories folder from Settings, read again on every validation so a
    /// change takes effect at once. Worktrees can only be removed from inside it; while it is unset
    /// (the default) or unusable, every worktree removal is rejected.
    public init(home: URL, reposFolder: @escaping @Sendable () -> URL? = { nil }) {
        self.home = home
        self.reposFolder = reposFolder
        let developer = home.appending(path: "Library/Developer", directoryHint: .isDirectory)
        let caches = home.appending(path: "Library/Caches", directoryHint: .isDirectory)
        roots = [
            developer.appending(path: "CoreSimulator/Devices"),
            developer.appending(path: "Xcode/DerivedData"),
            developer.appending(path: "Xcode/DocumentationCache"),
            developer.appending(path: "Xcode/UserData/Previews"),
            caches.appending(path: "org.carthage.CarthageKit/DerivedData"),
            caches.appending(path: "org.swift.swiftpm"),
            // Extracted crate sources: Cargo unpacks them again from `registry/cache`.
            home.appending(path: ".cargo/registry/src"),
        ].map(Self.resolve)
    }

    /// Anything the action would touch must pass: a root or anything below it to empty a directory,
    /// strictly below a root to remove one.
    public func validate(_ action: CleanupAction) throws {
        // Created on each validation, so a disk mounted after launch counts.
        if AndroidPaths(home: home).allows(action) { return }
        switch action {
        case let .emptyDirectory(url):
            let path = Self.resolve(url)
            guard roots.contains(where: { Self.isInside(path, of: $0, strictly: false) }) else {
                throw Violation.outsideAllowlist(path.path)
            }
        case let .removeDirectory(url):
            let path = Self.resolve(url)
            guard roots.contains(where: { Self.isInside(path, of: $0, strictly: true) }) else {
                // Either a root itself (which must be emptied, not removed) or somewhere else entirely.
                throw roots.contains(path)
                    ? Violation.notStrictlyBelowRoot(path.path)
                    : Violation.outsideAllowlist(path.path)
            }
        case let .simctl(arguments):
            guard Self.isAllowed(simctl: arguments) else {
                throw Violation.notAllowed("simctl " + arguments.joined(separator: " "))
            }
        case let .gitWorktreeRemove(repo, path):
            // Only worktrees inside the repositories folder from Settings, and never the project's own checkout.
            guard let folder = reposFolder(), ReposFolderValidator.validate(folder, home: home) == nil else {
                throw Violation.reposFolderUnavailable
            }
            let projects = Self.resolve(folder)
            let repo = Self.resolve(repo)
            let path = Self.resolve(path)
            guard Self.isInside(repo, of: projects, strictly: true) else {
                throw Violation.outsideAllowlist(repo.path)
            }
            guard Self.isInside(path, of: projects, strictly: true), path != repo else {
                throw Violation.outsideAllowlist(path.path)
            }
        case let .removeBuildFolder(repo, path):
            try validate(buildFolder: path, of: repo)
        case .toolCommand:
            // The closed enum is the allowlist: the action carries no paths or arguments.
            break
        }
    }

    /// A build folder of a repository inside the repositories folder: a known name next to its
    /// ecosystem's file, and nothing that is, or could be, someone's checkout.
    private func validate(buildFolder url: URL, of repo: URL) throws {
        guard let folder = reposFolder(), ReposFolderValidator.validate(folder, home: home) == nil else {
            throw Violation.reposFolderUnavailable
        }
        let repo = Self.resolve(repo)
        let path = Self.resolve(url)
        guard Self.isInside(repo, of: Self.resolve(folder), strictly: true) else {
            throw Violation.outsideAllowlist(repo.path)
        }
        guard Self.isInside(path, of: repo, strictly: true) else {
            throw Violation.outsideAllowlist(path.path)
        }
        var isDirectory: ObjCBool = false
        let git = repo.appending(path: ".git").path
        guard FileManager.default.fileExists(atPath: git, isDirectory: &isDirectory), isDirectory.boolValue,
              (try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)) == nil,
              BuildFolderKind.kind(of: path) != nil,
              !BuildFolderKind.holdsCheckout(path)
        else { throw Violation.notAllowed(path.path) }

        let components = path.pathComponents.dropFirst(repo.pathComponents.count)
        guard !components.contains(".git") else { throw Violation.notAllowed(path.path) }
        // A `.git` in between means another repository or a worktree.
        var between = repo
        for component in components.dropLast() {
            between.append(path: component)
            guard !FileManager.default.fileExists(atPath: between.appending(path: ".git").path) else {
                throw Violation.notAllowed(path.path)
            }
        }
    }

    /// The `simctl` invocations the script makes: `erase <UDID>`, `delete unavailable`, `runtime delete <id>`
    /// and the preview set. Nothing else.
    static func isAllowed(simctl arguments: [String]) -> Bool {
        guard let first = arguments.first else { return false }
        switch first {
        case "erase": return arguments.count == 2 && isUUID(arguments[1])
        case "delete": return arguments == ["delete", "unavailable"]
        case "runtime": return arguments.count == 3 && arguments[1] == "delete" && isUUID(arguments[2])
        case "--set": return arguments == ["--set", "previews", "delete", "all"]
        default: return false
        }
    }

    /// Simulator and runtime ids are UUIDs: `booted`, `all` and other selectors never match.
    private static func isUUID(_ text: String) -> Bool {
        UUID(uuidString: text) != nil
    }

    /// Standardizes `..` and resolves symlinks, also in the part of the path that doesn't exist yet:
    /// the deepest existing ancestor is resolved and the rest is appended.
    static func resolve(_ url: URL) -> URL {
        var existing = url.standardizedFileURL
        var rest: [String] = []
        while !FileManager.default.fileExists(atPath: existing.path), existing.pathComponents.count > 1 {
            rest.insert(existing.lastPathComponent, at: 0)
            existing = existing.deletingLastPathComponent()
        }
        var resolved = existing.resolvingSymlinksInPath()
        for component in rest { resolved.append(path: component) }
        return resolved.standardizedFileURL
    }

    static func isInside(_ path: URL, of root: URL, strictly: Bool) -> Bool {
        let path = path.pathComponents
        let root = root.pathComponents
        guard path.count >= root.count, Array(path.prefix(root.count)) == root else { return false }
        return !strictly || path.count > root.count
    }
}
