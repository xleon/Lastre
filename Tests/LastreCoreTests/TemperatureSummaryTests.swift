import Testing
@testable import LastreCore

@Suite struct TemperatureSummaryTests {
    /// Trimmed copy of the HID sensor list of a MacBook Air M1 on macOS 27.
    static let m1: [TemperatureSensor] = [
        .init(name: "pACC MTR Temp Sensor0", celsius: 62),
        .init(name: "pACC MTR Temp Sensor1", celsius: 64),
        .init(name: "pACC MTR Temp Sensor2", celsius: 60),
        .init(name: "pACC MTR Temp Sensor3", celsius: 66),
        .init(name: "eACC MTR Temp Sensor0", celsius: 48),
        .init(name: "eACC MTR Temp Sensor1", celsius: 50),
        .init(name: "GPU MTR Temp Sensor0", celsius: 52),
        .init(name: "GPU MTR Temp Sensor1", celsius: 56),
        .init(name: "SOC MTR Temp Sensor0", celsius: 45),
        .init(name: "PMGR SOC Die Temp Sensor0", celsius: 47),
        .init(name: "NAND CH0 temp", celsius: 38),
        .init(name: "gas gauge battery", celsius: 31),
        .init(name: "PMU tdev1", celsius: -22),
        .init(name: "PMU tdie1", celsius: 55),
    ]

    @Test func classifiesChipAndGPU() throws {
        let summary = TemperatureSummary.compute(Self.m1)
        let chip = try #require(summary.chip)
        #expect(chip.count == 6)
        #expect(chip.maximum == 66)
        #expect(chip.average == 350.0 / 6)
        #expect(chip.performanceAverage == 63)
        let gpu = try #require(summary.gpu)
        #expect(gpu.count == 2)
        #expect(gpu.average == 54)
        #expect(gpu.maximum == 56)
        #expect(gpu.performanceAverage == nil)
    }

    @Test func discardsValuesOutsideTheValidRange() throws {
        let summary = TemperatureSummary.compute([
            .init(name: "pACC MTR Temp Sensor0", celsius: -22),
            .init(name: "pACC MTR Temp Sensor1", celsius: 0),
            .init(name: "pACC MTR Temp Sensor2", celsius: 151),
            .init(name: "pACC MTR Temp Sensor3", celsius: 1),
            .init(name: "pACC MTR Temp Sensor4", celsius: 150),
            .init(name: "GPU MTR Temp Sensor0", celsius: 0),
        ])
        let chip = try #require(summary.chip)
        #expect(chip.count == 2)
        #expect(chip.maximum == 150)
        #expect(summary.gpu == nil)
    }

    @Test func fallsBackToPMUDieWithoutCoreSensors() throws {
        let summary = TemperatureSummary.compute([
            .init(name: "PMU tdie1", celsius: 50),
            .init(name: "PMU tdie2", celsius: 60),
            .init(name: "PMU tdev1", celsius: 20),
        ])
        let chip = try #require(summary.chip)
        #expect(chip.count == 2)
        #expect(chip.average == 55)
        #expect(chip.performanceAverage == nil)
    }

    @Test func noSensorsGivesNothing() {
        #expect(TemperatureSummary.compute([]) == TemperatureSummary())
    }
}
