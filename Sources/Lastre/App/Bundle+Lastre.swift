import Foundation

extension Bundle {
    /// The app's resource bundle (its string catalog). Use it instead of `Bundle.module`: the accessor
    /// the older SwiftPM build system generates (Xcode 26) looks only at the root of Lastre.app, where
    /// `scripts/bundle.sh` can't put it because codesign rejects unsealed files there, and at the build
    /// folder, which Homebrew deletes after installing. When both are missing it crashes the app.
    static let lastre: Bundle = {
        let name = "Lastre_Lastre.bundle"
        for folder in [Bundle.main.resourceURL, Bundle.main.bundleURL] {
            if let folder, let bundle = Bundle(url: folder.appending(path: name)) { return bundle }
        }
        // `swift run` and a bare binary: the build folder, through SwiftPM's own lookup.
        return .module
    }()
}
