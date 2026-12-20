import Darwin
import Foundation
import Testing
@testable import LastreCore

@Suite struct SystemInfoTests {
    @Test func bootDateFromTimeval() {
        let date = SystemInfo.bootDate(from: timeval(tv_sec: 1_700_000_000, tv_usec: 500_000))
        #expect(date.timeIntervalSince1970 == 1_700_000_000.5)
    }

    @Test func currentValuesAreSane() {
        let info = SystemInfo.current()
        #expect(!info.chipName.isEmpty)
        #expect(info.physicalMemory > 0)
        #expect(info.bootDate < Date())
        #expect(info.bootDate > Date(timeIntervalSince1970: 0))
    }
}
