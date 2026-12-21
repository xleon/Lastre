import Testing
@testable import LastreCore

@Suite struct AppVersionTests {
    @Test func readsTheShortVersion() {
        #expect(AppVersion.shortVersion(from: ["CFBundleShortVersionString": "0.1.0"]) == "0.1.0")
    }

    @Test func missingKeyIsNil() {
        #expect(AppVersion.shortVersion(from: ["CFBundleVersion": "1"]) == nil)
    }

    @Test func emptyStringIsNil() {
        #expect(AppVersion.shortVersion(from: ["CFBundleShortVersionString": ""]) == nil)
    }

    @Test func nilInfoIsNil() {
        #expect(AppVersion.shortVersion(from: nil) == nil)
    }
}
