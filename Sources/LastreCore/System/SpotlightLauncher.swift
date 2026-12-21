import Foundation

/// `~/Applications/Lastre.app`: a small app with Lastre's icon that opens the Homebrew install
/// through its stable `opt` path, so Spotlight and Launchpad find Lastre and the launcher keeps
/// working after `brew upgrade`. The formula can't make it (Homebrew only writes inside its
/// prefix), so the app does; `scripts/lastre-launcher` makes the same bundle by hand.
public struct SpotlightLauncher: Sendable {
    public static let bundleIdentifier = "net.xleon.Lastre.launcher"
    static let executableName = "launcher"

    public enum Status: Equatable, Sendable {
        case missing
        case installed
        /// Something else is at the launcher's path: it's never replaced or deleted.
        case foreign
    }

    public enum Failure: Error, Equatable {
        case foreignBundle
    }

    /// Where the launcher goes: `Lastre.app` inside the user's Applications folder.
    public let url: URL

    public init(applicationsFolder: URL) {
        url = applicationsFolder.appendingPathComponent("Lastre.app", isDirectory: true)
    }

    /// The stable path to open for a bundle in the formula's keg: `<prefix>/opt/lastre/Lastre.app`
    /// for `<prefix>/Cellar/lastre/<version>/Lastre.app`, or the `opt` path itself. Nil elsewhere.
    public static func optPath(forBundlePath path: String) -> String? {
        if path.contains("/opt/lastre/") { return path }
        guard let range = path.range(of: "/Cellar/lastre/") else { return nil }
        let prefix = path[..<range.lowerBound]
        return "\(prefix)/opt/lastre/Lastre.app"
    }

    public func status(fileManager: FileManager = .default) -> Status {
        guard fileManager.fileExists(atPath: url.path) else { return .missing }
        let info = url.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: info),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              plist["CFBundleIdentifier"] as? String == Self.bundleIdentifier
        else { return .foreign }
        return .installed
    }

    /// Writes the launcher, replacing an earlier one. `target` is the app it opens; `icon` the
    /// `.icns` it shows.
    public func install(target: String, icon: URL, fileManager: FileManager = .default) throws {
        if status(fileManager: fileManager) == .foreign { throw Failure.foreignBundle }
        try? fileManager.removeItem(at: url)

        let contents = url.appendingPathComponent("Contents", isDirectory: true)
        let macOS = contents.appendingPathComponent("MacOS", isDirectory: true)
        let resources = contents.appendingPathComponent("Resources", isDirectory: true)
        try fileManager.createDirectory(at: macOS, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: resources, withIntermediateDirectories: true)

        try fileManager.copyItem(at: icon, to: resources.appendingPathComponent("AppIcon.icns"))

        let executable = macOS.appendingPathComponent(Self.executableName)
        let script = "#!/bin/sh\nexec /usr/bin/open \(Self.shellQuoted(target))\n"
        try Data(script.utf8).write(to: executable)
        try fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)

        let plist: [String: Any] = [
            "CFBundleExecutable": Self.executableName,
            "CFBundleIdentifier": Self.bundleIdentifier,
            "CFBundleName": "Lastre",
            "CFBundlePackageType": "APPL",
            "CFBundleIconFile": "AppIcon",
            "LSMinimumSystemVersion": "14.0",
            "LSUIElement": true,
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: contents.appendingPathComponent("Info.plist"))
    }

    /// Deletes the launcher if it's one; anything else at its path stays.
    public func remove(fileManager: FileManager = .default) throws {
        switch status(fileManager: fileManager) {
        case .missing: return
        case .foreign: throw Failure.foreignBundle
        case .installed: try fileManager.removeItem(at: url)
        }
    }

    static func shellQuoted(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
