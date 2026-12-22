import Foundation

/// The build folders Lastre knows how to delete (`docs/DESIGN.md`): a folder name counts only next
/// to its ecosystem's file.
enum BuildFolderKind: CaseIterable, Sendable {
    case rust, swiftPM, flutter, node

    var folderNames: Set<String> {
        switch self {
        case .rust: ["target"]
        case .swiftPM: [".build"]
        case .flutter: ["build", ".dart_tool"]
        case .node: ["node_modules"]
        }
    }

    /// The file the folder's parent must have.
    var marker: String {
        switch self {
        case .rust: "Cargo.toml"
        case .swiftPM: "Package.swift"
        case .flutter: "pubspec.yaml"
        case .node: "package.json"
        }
    }

    var label: String {
        switch self {
        case .rust: "Rust"
        case .swiftPM: "SwiftPM"
        case .flutter: "Flutter"
        case .node: "Node"
        }
    }

    static func kind(of folder: URL) -> BuildFolderKind? {
        guard let kind = allCases.first(where: { $0.folderNames.contains(folder.lastPathComponent) }) else { return nil }
        var isDirectory: ObjCBool = false
        let marker = folder.deletingLastPathComponent().appending(path: kind.marker).path
        guard FileManager.default.fileExists(atPath: marker, isDirectory: &isDirectory), !isDirectory.boolValue else { return nil }
        return kind
    }

    /// Whether the folder or one of its immediate children is a checkout (a repository or a linked
    /// worktree, such as a deploy branch checked out in `build/web`). Deleting it could lose work.
    /// Deeper ones are normal: SwiftPM clones its dependencies into `.build/checkouts`.
    static func holdsCheckout(_ folder: URL) -> Bool {
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: folder.appending(path: ".git").path) { return true }
        let children = (try? fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey])) ?? []
        return children.contains { child in
            // A symlinked child (`npm link`) is only removed as a link.
            (try? child.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
                && fileManager.fileExists(atPath: child.appending(path: ".git").path)
        }
    }
}
