import Testing
@testable import LastreCore

@Suite struct AppIdentityTests {
    @Test func nestedHelperKeepsTheOutermostApp() {
        let path = "/Applications/Fake Editor.app/Contents/Frameworks/Fake Helper.app/Contents/MacOS/Fake Helper"
        let identity = AppIdentity.resolve(executablePath: path)
        #expect(identity.bundlePath == "/Applications/Fake Editor.app")
        #expect(identity.name == "Fake Editor")
    }

    @Test func plainAppUsesTheBundleName() {
        let identity = AppIdentity.resolve(executablePath: "/Applications/Nope.app/Contents/MacOS/Nope")
        #expect(identity == AppIdentity(name: "Nope", bundlePath: "/Applications/Nope.app"))
    }

    @Test func executableWithoutAppUsesItsName() {
        let identity = AppIdentity.resolve(executablePath: "/usr/libexec/syspolicyd")
        #expect(identity == AppIdentity(name: "syspolicyd", bundlePath: nil))
    }

    @Test func realBundleUsesItsDisplayName() {
        let identity = AppIdentity.resolve(executablePath: "/System/Applications/Calculator.app/Contents/MacOS/Calculator")
        #expect(identity.bundlePath == "/System/Applications/Calculator.app")
        #expect(identity.name == "Calculator")
    }

    @Test func unreadablePidFallsBackToItsNumber() {
        #expect(AppIdentity.resolve(pid: 2_000_000).name == "2000000")
    }
}
