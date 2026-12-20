import Foundation
import Testing
@testable import LastreCore

@Suite struct CPUTopologyTests {
    @Test func decodesClusterTypeData() {
        #expect(CPUTopology.decodeClusterType(Data("E\0".utf8)) == "E")
        #expect(CPUTopology.decodeClusterType(Data("P".utf8)) == "P")
        #expect(CPUTopology.decodeClusterType(Data([0])) == nil)
        #expect(CPUTopology.decodeClusterType(Data()) == nil)
    }

    @Test func ioRegistryWinsOverPerfLevels() {
        let types = [0: "E", 1: "E", 2: "P", 3: "P"]
        let kinds = CPUTopology.kinds(clusterTypes: types, efficiencyCount: 1, count: 4)
        #expect(kinds == [.efficiency, .efficiency, .performance, .performance])
    }

    @Test func fallsBackToPerfLevels() {
        let kinds = CPUTopology.kinds(clusterTypes: [:], efficiencyCount: 4, count: 8)
        #expect(kinds == Array(repeating: .efficiency, count: 4) + Array(repeating: .performance, count: 4))
    }

    @Test func incompleteIORegistryFallsBack() {
        let kinds = CPUTopology.kinds(clusterTypes: [0: "E"], efficiencyCount: 1, count: 2)
        #expect(kinds == [.efficiency, .performance])
    }

    @Test func noLevelsMeansUnknown() {
        #expect(CPUTopology.kinds(clusterTypes: [:], efficiencyCount: nil, count: 4) == Array(repeating: .unknown, count: 4))
        #expect(CPUTopology.kinds(clusterTypes: [:], efficiencyCount: nil, count: 0) == [])
    }
}
