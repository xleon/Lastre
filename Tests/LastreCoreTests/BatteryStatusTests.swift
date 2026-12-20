import Testing
@testable import LastreCore

@Suite struct BatteryStatusTests {
    private func battery(
        current: Int? = 80, max: Int? = 100, state: String? = "AC Power", charging: Bool? = false
    ) -> [String: Any] {
        var d: [String: Any] = ["Type": "InternalBattery"]
        if let current { d["Current Capacity"] = current }
        if let max { d["Max Capacity"] = max }
        if let state { d["Power Source State"] = state }
        if let charging { d["Is Charging"] = charging }
        return d
    }

    @Test func acCharging() {
        let status = BatteryStatus.parse([battery(current: 50, charging: true)])
        #expect(status == BatteryStatus(level: 0.5, state: .charging))
    }

    @Test func acNotCharging() {
        let status = BatteryStatus.parse([battery()])
        #expect(status == BatteryStatus(level: 0.8, state: .pluggedIn))
    }

    @Test func onBattery() {
        let status = BatteryStatus.parse([battery(current: 30, state: "Battery Power")])
        #expect(status == BatteryStatus(level: 0.3, state: .onBattery))
    }

    @Test func emptyList() {
        #expect(BatteryStatus.parse([]) == nil)
    }

    @Test func onlyAUPS() {
        let ups: [String: Any] = [
            "Type": "UPS", "Current Capacity": 90, "Max Capacity": 100, "Power Source State": "AC Power",
        ]
        #expect(BatteryStatus.parse([ups]) == nil)
    }

    @Test func picksTheInternalBatteryAmongSources() {
        let ups: [String: Any] = ["Type": "UPS", "Current Capacity": 10, "Max Capacity": 100]
        #expect(BatteryStatus.parse([ups, battery()])?.percent == 80)
    }

    @Test func missingKeys() {
        #expect(BatteryStatus.parse([battery(current: nil)]) == nil)
        #expect(BatteryStatus.parse([battery(max: nil)]) == nil)
        #expect(BatteryStatus.parse([battery(max: 0)]) == nil)
        #expect(BatteryStatus.parse([battery(state: nil)])?.state == .onBattery)
        #expect(BatteryStatus.parse([battery(charging: nil)])?.state == .pluggedIn)
    }

    @Test func symbolCutoffs() {
        let cases: [(Int, String)] = [
            (0, "battery.0"), (12, "battery.0"), (13, "battery.25"), (37, "battery.25"),
            (38, "battery.50"), (62, "battery.50"), (63, "battery.75"), (87, "battery.75"),
            (88, "battery.100"), (100, "battery.100"),
        ]
        for (percent, symbol) in cases {
            let status = BatteryStatus(level: Double(percent) / 100, state: .onBattery)
            #expect(status.symbolName == symbol, "\(percent) %")
        }
        #expect(BatteryStatus(level: 0.1, state: .charging).symbolName == "battery.100.bolt")
    }

    @Test func redBelowTwentyPercent() {
        #expect(BatteryStatus(level: 0.19, state: .onBattery).isLow)
        #expect(!BatteryStatus(level: 0.20, state: .onBattery).isLow)
    }

    @Test func readerDoesNotCrash() {
        _ = BatteryReader().read()
    }
}
