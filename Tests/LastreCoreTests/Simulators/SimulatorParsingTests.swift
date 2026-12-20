import Foundation
import Testing
@testable import LastreCore

@Suite struct SimulatorParsingTests {
    // MARK: simctl list devices

    @Test func parsesTheRealDeviceList() throws {
        let devices = try SimctlDevices.parse(Data(SimctlFixtures.devices.utf8))
        #expect(devices.count == 5)
        #expect(devices.allSatisfy { $0.isShutdown && $0.isAvailable })
        let duo = try #require(devices.first { $0.udid == "5A9C1688-442F-43C0-B4CC-7B94D341C86B" })
        #expect(duo.name == "iPhone Duo")
        #expect(duo.runtimeID == "com.apple.CoreSimulator.SimRuntime.iOS-27-2-iPhone19-4")
    }

    @Test func sortsByNameThenUDID() throws {
        let devices = try SimctlDevices.parse(Data(SimctlFixtures.devices.utf8))
        #expect(devices.map(\.name) == ["iPhone 18 Pro", "iPhone 18 Pro", "iPhone 18 Pro Max", "iPhone 18 Pro Max", "iPhone Duo"])
        #expect(devices[0].udid < devices[1].udid)
    }

    @Test func readsABootedAndAnUnavailableDevice() throws {
        let json = """
        {"devices": {"com.apple.CoreSimulator.SimRuntime.iOS-26-0": [
          {"udid": "A", "name": "Booted one", "state": "Booted", "isAvailable": true},
          {"udid": "B", "name": "Gone", "state": "Shutdown", "isAvailable": false},
          {"udid": "C", "name": "No flag", "state": "Shutdown"}
        ]}}
        """
        let devices = try SimctlDevices.parse(Data(json.utf8))
        #expect(devices.first { $0.udid == "A" }?.isShutdown == false)
        #expect(devices.first { $0.udid == "B" }?.isAvailable == false)
        #expect(devices.first { $0.udid == "C" }?.isAvailable == true)
    }

    @Test func rejectsGarbageAndAcceptsAnEmptyList() throws {
        #expect(throws: (any Error).self) { try SimctlDevices.parse(Data("not json".utf8)) }
        #expect(try SimctlDevices.parse(Data(#"{"devices": {}}"#.utf8)).isEmpty)
    }

    // MARK: simctl runtime list

    @Test func parsesTheRealRuntimeList() throws {
        let runtimes = try SimRuntimes.parse(Data(SimctlFixtures.runtimes.utf8))
        #expect(runtimes.map(\.version) == ["27.2", "27.2", "27.3"])
        #expect(runtimes.allSatisfy { $0.deletable })
        #expect(runtimes.last?.sizeBytes == 8_931_977_716)
        #expect(runtimes.allSatisfy { $0.lastUsedAt == nil })
    }

    @Test func readsLastUsedAt() throws {
        let json = """
        {"U1": {"identifier": "U1", "runtimeIdentifier": "r.iOS-26-0", "platformIdentifier": "p", "version": "26.0",
                "deletable": true, "lastUsedAt": "2026-11-29T11:29:39Z", "sizeBytes": 5}}
        """
        let runtime = try #require(SimRuntimes.parse(Data(json.utf8)).first)
        #expect(runtime.lastUsedAt == ISO8601DateFormatter().date(from: "2026-11-29T11:29:39Z"))
        #expect(try SimRuntimes.parse(Data("{}".utf8)).isEmpty)
    }

    // MARK: Names

    @Test func prettyNamesStopAtTheFirstNonDigitSegment() {
        #expect(RuntimeName.pretty("com.apple.CoreSimulator.SimRuntime.iOS-27-2") == "iOS 27.2")
        #expect(RuntimeName.pretty("com.apple.CoreSimulator.SimRuntime.iOS-27-2-iPhone19-4") == "iOS 27.2")
        #expect(RuntimeName.pretty("com.apple.CoreSimulator.SimRuntime.watchOS-11-0") == "watchOS 11.0")
        #expect(RuntimeName.pretty("com.apple.CoreSimulator.SimRuntime.xrOS") == "xrOS")
        #expect(RuntimeName.variant(of: "com.apple.CoreSimulator.SimRuntime.iOS-27-2-iPhone19-4") == "iPhone19-4")
        #expect(RuntimeName.variant(of: "com.apple.CoreSimulator.SimRuntime.iOS-27-2") == nil)
        #expect(RuntimeName.platform(of: "com.apple.CoreSimulator.SimRuntime.tvOS-18-1") == "tvOS")
    }

    @Test func aPerDeviceRuntimeCountsAsUsingTheBaseOne() {
        let base = "com.apple.CoreSimulator.SimRuntime.iOS-27-2"
        #expect(RuntimeName.device(base, uses: base))
        #expect(RuntimeName.device(base + "-iPhone19-4", uses: base))
        #expect(!RuntimeName.device("com.apple.CoreSimulator.SimRuntime.iOS-27-3", uses: base))
        #expect(!RuntimeName.device(base + "0", uses: base))
    }

    // MARK: Superseded runtimes

    private func runtime(
        _ id: String, _ platform: String, _ version: String, deletable: Bool = true,
        runtimeIdentifier: String? = nil
    ) -> SimRuntime {
        SimRuntime(
            identifier: id, runtimeIdentifier: runtimeIdentifier ?? "com.apple.CoreSimulator.SimRuntime.\(platform)-\(version.replacingOccurrences(of: ".", with: "-"))",
            platformIdentifier: "com.apple.platform.\(platform)", version: version, deletable: deletable, sizeBytes: 1)
    }

    @Test func keepsTheNewestOfEachFamily() {
        let all = [
            runtime("a", "iOS", "26.0"), runtime("b", "iOS", "26.2"), runtime("c", "iOS", "26.4"),
            runtime("d", "iOS", "27.0"),
            runtime("e", "watchOS", "26.0"), runtime("f", "watchOS", "26.1"),
        ]
        let result = SupersededRuntimes.select(all, bootedRuntimeIDs: [])
        #expect(result.map(\.runtime.identifier) == ["a", "e", "b"])
        #expect(result.map(\.keeping.identifier) == ["c", "f", "c"])
    }

    @Test func comparesVersionsAsNumbers() {
        let all = [runtime("a", "iOS", "26.9"), runtime("b", "iOS", "26.10")]
        #expect(SupersededRuntimes.select(all, bootedRuntimeIDs: []).map(\.runtime.identifier) == ["a"])
    }

    @Test func skipsRuntimesThatCannotBeDeleted() {
        let all = [runtime("a", "iOS", "26.0", deletable: false), runtime("b", "iOS", "26.1")]
        #expect(SupersededRuntimes.select(all, bootedRuntimeIDs: []).isEmpty)
    }

    @Test func skipsRuntimesABootedDeviceUses() {
        let all = [runtime("a", "iOS", "26.0"), runtime("b", "iOS", "26.1"), runtime("c", "iOS", "26.2")]
        let booted: Set = ["com.apple.CoreSimulator.SimRuntime.iOS-26-0"]
        #expect(SupersededRuntimes.select(all, bootedRuntimeIDs: booted).map(\.runtime.identifier) == ["b"])
    }

    @Test func aPerDeviceBuildOfTheNewestVersionIsNotSuperseded() {
        let all = [
            runtime("a", "iOS", "27.2"),
            runtime("b", "iOS", "27.2", runtimeIdentifier: "com.apple.CoreSimulator.SimRuntime.iOS-27-2-iPhone19-4"),
            runtime("c", "iOS", "27.3"),
        ]
        #expect(SupersededRuntimes.select(all, bootedRuntimeIDs: []).map(\.runtime.identifier) == ["a", "b"])
        let alone = Array(all.prefix(2))
        #expect(SupersededRuntimes.select(alone, bootedRuntimeIDs: []).isEmpty)
    }

    @Test func theRealRuntimesKeepOnlyTheNewest() throws {
        let runtimes = try SimRuntimes.parse(Data(SimctlFixtures.runtimes.utf8))
        let result = SupersededRuntimes.select(runtimes, bootedRuntimeIDs: [])
        #expect(result.count == 2)
        #expect(result.allSatisfy { $0.keeping.version == "27.3" })
    }
}
