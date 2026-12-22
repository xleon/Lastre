import Foundation

/// The Android and Gradle folders that can be deleted, as exact shapes below three base folders
/// (see "Categories specified here" in `docs/DESIGN.md`). A base may be a symlink (an external disk);
/// nothing below it may. The bases are resolved when the value is created, so create a new one to
/// see a disk mounted since.
public struct AndroidPaths: Sendable {
    /// `~/.gradle`.
    public let gradle: URL
    /// `~/Library/Android/sdk`.
    public let sdk: URL
    /// `~/.android/avd`.
    public let avd: URL

    public init(home: URL) {
        gradle = PathGuard.resolve(home.appending(path: ".gradle"))
        sdk = PathGuard.resolve(home.appending(path: "Library/Android/sdk"))
        avd = PathGuard.resolve(home.appending(path: ".android/avd"))
    }

    /// Whether there are AVDs, an SDK or Gradle at all: the section is hidden otherwise.
    public static func exists(home: URL) -> Bool {
        [".android/avd", "Library/Android/sdk", ".gradle"].contains {
            FileManager.default.fileExists(atPath: home.appending(path: $0).path)
        }
    }

    /// Only these: emptying `caches`, and removing a Gradle distribution, an NDK version, a system
    /// image or a Quick Boot snapshot.
    public func allows(_ action: CleanupAction) -> Bool {
        switch action {
        case let .emptyDirectory(url):
            return matches(url, below: gradle) { $0 == ["caches"] }
        case let .removeDirectory(url):
            return matches(url, below: gradle) {
                $0.count == 3 && $0[0] == "wrapper" && $0[1] == "dists" && $0[2].hasPrefix("gradle-")
            } || matches(url, below: sdk) {
                ($0.count == 2 && $0[0] == "ndk") || ($0.count == 4 && $0[0] == "system-images")
            } || matches(url, below: avd) {
                $0.count == 3 && $0[0].hasSuffix(".avd") && $0[1] == "snapshots" && $0[2] == "default_boot"
            }
        case .simctl, .gitWorktreeRemove, .removeBuildFolder, .toolCommand:
            return false
        }
    }

    /// Whether `url`, resolved, is below `base` with an accepted shape. The same components must end
    /// the unresolved path, so a symlink below the base that points to another folder is rejected,
    /// as is one that points nowhere.
    private func matches(_ url: URL, below base: URL, shape: ([String]) -> Bool) -> Bool {
        let path = PathGuard.resolve(url)
        guard PathGuard.isInside(path, of: base, strictly: true) else { return false }
        let relative = Array(path.pathComponents.dropFirst(base.pathComponents.count))
        return shape(relative)
            && Array(url.standardizedFileURL.pathComponents.suffix(relative.count)) == relative
            && (try? FileManager.default.destinationOfSymbolicLink(atPath: url.standardizedFileURL.path)) == nil
    }
}
