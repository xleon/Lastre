import Foundation
import Testing
@testable import LastreCore

@Suite struct ThermalLevelTests {
    @Test func mapsEveryProcessInfoState() {
        #expect(ThermalLevel(.nominal) == .nominal)
        #expect(ThermalLevel(.fair) == .fair)
        #expect(ThermalLevel(.serious) == .serious)
        #expect(ThermalLevel(.critical) == .critical)
    }
}
