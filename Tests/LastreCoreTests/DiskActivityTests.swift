import Foundation
import Testing

@testable import LastreCore

struct DiskActivityTests {
    private func sample(_ disks: [UInt64: (UInt64, UInt64)], at seconds: Double) -> DiskSample {
        DiskSample(disks: disks.mapValues { .init(read: $0.0, written: $0.1) }, uptimeNanos: UInt64(seconds * 1e9))
    }

    @Test func addsUpEveryDisk() {
        let rate = DiskRate.compute(
            previous: sample([1: (1000, 0), 2: (0, 500)], at: 1), current: sample([1: (5000, 200), 2: (2000, 700)], at: 3))
        #expect(rate == DiskRate(read: 3000, written: 200))
        #expect(rate?.total == 3200)
    }

    @Test func aDiskJustAttachedOrDetachedDoesNotCount() {
        let rate = DiskRate.compute(
            previous: sample([1: (0, 0), 2: (9000, 9000)], at: 1), current: sample([1: (100, 0), 3: (8000, 8000)], at: 2))
        #expect(rate == DiskRate(read: 100, written: 0))
    }

    @Test func aCounterThatWentDownContributesZero() {
        let rate = DiskRate.compute(previous: sample([1: (500, 500)], at: 1), current: sample([1: (100, 600)], at: 2))
        #expect(rate == DiskRate(read: 0, written: 100))
    }

    @Test func worksWithTheLongestSamplingInterval() {
        #expect(DiskRate.compute(previous: sample([:], at: 1), current: sample([:], at: 6.1)) != nil)
    }

    @Test func readingsTooFarApartOrOutOfOrderGiveNoRate() {
        #expect(DiskRate.compute(previous: sample([:], at: 1), current: sample([:], at: 60)) == nil)
        #expect(DiskRate.compute(previous: sample([:], at: 2), current: sample([:], at: 2)) == nil)
    }

    @Test func readsTheCountersOfADriver() {
        let statistics: [String: Any] = ["Bytes (Read)": 12, "Bytes (Write)": 34, "Total Time (Read)": 5]
        #expect(DiskReader.counters(from: statistics) == .init(read: 12, written: 34))
        #expect(DiskReader.counters(from: ["Bytes (Read)": 12]) == nil)
    }
}
