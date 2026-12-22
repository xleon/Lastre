import Foundation
import Testing

@testable import LastreCore

struct ProcessTrafficTests {
    private func traffic(_ received: [String: UInt64], at seconds: Double) -> ProcessTraffic {
        ProcessTraffic(received: received, uptimeNanos: UInt64(seconds * 1e9))
    }

    @Test func parsesNettopOutput() {
        let output = ",bytes_in,\napsd.385,5684,\nGoogle Chrome H.912,120,\na,b.7,3,\n"
        #expect(ProcessTraffic.parse(output) == ["apsd.385": 5684, "Google Chrome H.912": 120, "a,b.7": 3])
    }

    @Test(arguments: ["", "nettop: error\n", "time,,bytes_in,\n"])
    func rejectsUnexpectedOutput(output: String) {
        #expect(ProcessTraffic.parse(output) == nil)
    }

    @Test func sumsWhatEachProcessReceived() {
        let rate = ProcessTraffic.rate(
            previous: traffic(["a.1": 1000, "b.2": 500], at: 1), current: traffic(["a.1": 3000, "b.2": 1500], at: 3))
        #expect(rate == 1500)
    }

    /// A process that ends takes its bytes with it; it must not hide what the others receive.
    @Test func aProcessThatEndedOrShrankContributesZero() {
        let rate = ProcessTraffic.rate(
            previous: traffic(["a.1": 1000, "gone.2": 9_000_000, "c.3": 800], at: 1),
            current: traffic(["a.1": 3000, "c.3": 100], at: 3))
        #expect(rate == 1000)
    }

    @Test func aNewProcessContributesAllItReceived() {
        #expect(ProcessTraffic.rate(previous: traffic([:], at: 1), current: traffic(["a.1": 400], at: 3)) == 200)
    }

    @Test func readingsTooFarApartOrOutOfOrderGiveNoRate() {
        #expect(ProcessTraffic.rate(previous: traffic([:], at: 1), current: traffic(["a.1": 1], at: 60)) == nil)
        #expect(ProcessTraffic.rate(previous: traffic([:], at: 3), current: traffic(["a.1": 1], at: 3)) == nil)
    }

    @Test func readsThisMac() async throws {
        let traffic = try #require(await ProcessTrafficReader().read())
        #expect(traffic.uptimeNanos > 0)
    }
}
