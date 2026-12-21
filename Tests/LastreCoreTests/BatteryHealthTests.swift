import Foundation
import Testing
@testable import LastreCore

@Suite struct BatteryHealthTests {
    private func json(health: String?, capacity: String? = "\"79%\"") -> Data {
        var fields: [String] = []
        if let health { fields.append("\"sppower_battery_health\": \(health)") }
        if let capacity { fields.append("\"sppower_battery_health_maximum_capacity\": \(capacity)") }
        fields.append("\"sppower_battery_cycle_count\": 190")
        return Data("""
        {"SPPowerDataType": [
          {"_name": "spcharger_information", "sppower_ac_charger_watts": "70"},
          {"_name": "spbattery_information", "sppower_battery_health_info": {\(fields.joined(separator: ", "))}}
        ]}
        """.utf8)
    }

    private let registry: [String: Any] = ["CycleCount": 194, "DesignCycleCount9C": 1000]

    @Test func combinesRegistryAndSystemProfiler() {
        let health = BatteryHealth.parse(registry: registry, systemProfiler: json(health: "\"Check Battery\""))
        #expect(health == BatteryHealth(
            cycleCount: 194, designCycleCount: 1000, maximumCapacity: 79, condition: .serviceRecommended
        ))
    }

    @Test func conditions() {
        for (value, expected) in [
            ("\"Good\"", BatteryHealth.Condition.normal),
            ("\"normal\"", .normal),
            ("\"Poor\"", .serviceRecommended),
        ] {
            #expect(BatteryHealth.parse(registry: nil, systemProfiler: json(health: value))?.condition == expected)
        }
        #expect(BatteryHealth.parse(registry: nil, systemProfiler: json(health: nil))?.condition == nil)
        #expect(BatteryHealth.parse(registry: nil, systemProfiler: json(health: "\"\""))?.condition == nil)
    }

    @Test func maximumCapacityFormats() {
        for (value, expected) in [("\"79%\"", 79), ("\" 79 % \"", 79), ("79", 79)] {
            let health = BatteryHealth.parse(registry: nil, systemProfiler: json(health: nil, capacity: value))
            #expect(health?.maximumCapacity == expected, "\(value)")
        }
        for value in ["\"0%\"", "\"abc\"", "\"150%\"", nil] {
            let health = BatteryHealth.parse(registry: nil, systemProfiler: json(health: nil, capacity: value))
            #expect(health?.maximumCapacity == nil, "\(value ?? "nil")")
        }
    }

    @Test func aDesktopMacHasNoHealth() {
        let desktop = Data(#"{"SPPowerDataType": [{"sppower_ac_charger_watts": "70"}]}"#.utf8)
        #expect(BatteryHealth.parse(registry: nil, systemProfiler: desktop) == nil)
        #expect(BatteryHealth.parse(registry: nil, systemProfiler: nil) == nil)
    }

    @Test func malformedJSONKeepsTheRegistryCycles() {
        let health = BatteryHealth.parse(registry: registry, systemProfiler: Data("not json".utf8))
        #expect(health == BatteryHealth(cycleCount: 194, designCycleCount: 1000))
    }

    @Test func designCyclesAbsentOrZeroAreNil() {
        #expect(BatteryHealth.parse(registry: ["CycleCount": 5], systemProfiler: nil)?.designCycleCount == nil)
        let zero: [String: Any] = ["CycleCount": 5, "DesignCycleCount9C": 0]
        #expect(BatteryHealth.parse(registry: zero, systemProfiler: nil)?.designCycleCount == nil)
    }

    @Test func theRegistryCyclesWinAndTheJSONIsTheFallback() {
        let data = json(health: nil)
        #expect(BatteryHealth.parse(registry: registry, systemProfiler: data)?.cycleCount == 194)
        #expect(BatteryHealth.parse(registry: nil, systemProfiler: data)?.cycleCount == 190)
    }

    private struct StubRunner: CommandRunning {
        var result: Result<CommandResult, CommandError>
        func run(_ executable: URL, _ arguments: [String], timeout: Duration) async throws -> CommandResult {
            try result.get()
        }
    }

    @Test func aFailingRunnerFallsBackToTheRegistry() async {
        for result in [
            Result<CommandResult, CommandError>.failure(.timedOut),
            .success(CommandResult(status: 1, stdout: "{}")),
        ] {
            let health = await BatteryHealthReader(runner: StubRunner(result: result)).read()
            #expect(health?.maximumCapacity == nil)
            #expect(health?.condition == nil)
        }
    }

    @Test func theRunnerOutputIsParsed() async {
        let output = String(decoding: json(health: "\"Good\""), as: UTF8.self)
        let runner = StubRunner(result: .success(CommandResult(status: 0, stdout: output)))
        let health = await BatteryHealthReader(runner: runner).read()
        #expect(health?.maximumCapacity == 79)
        #expect(health?.condition == .normal)
    }

    @Test func theRealReaderDoesNotCrash() async {
        _ = await BatteryHealthReader().read()
    }
}
