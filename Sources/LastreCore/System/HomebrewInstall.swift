/// Whether the running app came from the Homebrew formula (`brew install xleon/tap/lastre`).
public enum HomebrewInstall {
    /// True for a bundle in the formula's keg: `<prefix>/Cellar/lastre/<version>/Lastre.app`,
    /// or the same bundle reached through the stable `<prefix>/opt/lastre/` link.
    public static func contains(bundlePath: String) -> Bool {
        bundlePath.contains("/Cellar/lastre/") || bundlePath.contains("/opt/lastre/")
    }
}
