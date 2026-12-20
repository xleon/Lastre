import Testing
@testable import LastreCore

@Suite struct FanReaderTests {
    @Test func missingFNumMeansNoFans() {
        #expect(FanReader.fans(read: { _ in nil }).isEmpty)
    }

    @Test func zeroFNumMeansNoFans() {
        #expect(FanReader.fans(read: { $0 == "FNum" ? 0 : 1000 }).isEmpty)
    }

    @Test func readsTwoFans() {
        let values: [String: Double] = [
            "FNum": 2,
            "F0Ac": 1200, "F0Mn": 1000, "F0Mx": 5800,
            "F1Ac": 0, "F1Mn": 1000, "F1Mx": 6200,
        ]
        let fans = FanReader.fans(read: { values[$0] })
        #expect(fans == [
            Fan(index: 0, current: 1200, minimum: 1000, maximum: 5800),
            Fan(index: 1, current: 0, minimum: 1000, maximum: 6200),
        ])
        #expect(!fans[0].isOff)
        #expect(fans[1].isOff)
    }

    @Test func skipsAFanWithoutCurrentSpeed() {
        let values: [String: Double] = ["FNum": 2, "F1Ac": 900]
        #expect(FanReader.fans(read: { values[$0] }).map(\.index) == [1])
    }
}
