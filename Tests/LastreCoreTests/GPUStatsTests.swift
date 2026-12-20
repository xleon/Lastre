import Testing
@testable import LastreCore

struct GPUStatsTests {
    @Test func readsDeviceUtilizationAsFraction() {
        #expect(GPUStats.utilization(from: ["Device Utilization %": 19]) == 0.19)
    }

    @Test func missingKeyIsNil() {
        #expect(GPUStats.utilization(from: ["Renderer Utilization %": 40]) == nil)
    }

    @Test func clampsAbove100() {
        #expect(GPUStats.utilization(from: ["Device Utilization %": 250]) == 1)
    }

    @Test func clampsNegative() {
        #expect(GPUStats.utilization(from: ["Device Utilization %": -5]) == 0)
    }

    @Test func wrongTypeIsNil() {
        #expect(GPUStats.utilization(from: ["Device Utilization %": "19"]) == nil)
    }

    @Test func emptyDictionaryIsNil() {
        #expect(GPUStats.utilization(from: [:]) == nil)
    }
}
