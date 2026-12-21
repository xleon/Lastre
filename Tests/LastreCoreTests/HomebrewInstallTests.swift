import Testing
@testable import LastreCore

@Suite struct HomebrewInstallTests {
    @Test(arguments: [
        "/opt/homebrew/Cellar/lastre/0.1.0/Lastre.app",
        "/opt/homebrew/opt/lastre/Lastre.app",
        "/usr/local/Cellar/lastre/HEAD-a6ae9df/Lastre.app",
    ])
    func formulaKegIsHomebrew(path: String) {
        #expect(HomebrewInstall.contains(bundlePath: path))
    }

    @Test(arguments: [
        "/Applications/Lastre.app",
        "/Users/me/Projects/Lastre/build/Lastre.app",
        "/opt/homebrew/Cellar/lastre-tools/1.0/Other.app",
    ])
    func otherPathsAreNot(path: String) {
        #expect(!HomebrewInstall.contains(bundlePath: path))
    }
}
