import Testing
@testable import LastreCore

@Suite struct NetworkFilterTests {
    private let up = NetworkFilter.flagUp
    private let loopback = NetworkFilter.flagLoopback

    @Test func countsEthernetAndWiFiInterfacesThatAreUp() {
        #expect(NetworkFilter.counts(name: "en0", flags: up))
        #expect(NetworkFilter.counts(name: "en12", flags: up))
    }

    @Test func skipsInterfacesThatAreDown() {
        #expect(!NetworkFilter.counts(name: "en0", flags: 0))
    }

    @Test func skipsLoopback() {
        #expect(!NetworkFilter.counts(name: "lo0", flags: up | loopback))
        #expect(!NetworkFilter.counts(name: "en0", flags: up | loopback))
    }

    @Test(arguments: ["utun3", "bridge0", "awdl0", "llw0", "anpi0", "ap1", "gif0", "stf0", "enx", "en"])
    func skipsVirtualInterfaces(name: String) {
        #expect(!NetworkFilter.counts(name: name, flags: up))
    }
}
