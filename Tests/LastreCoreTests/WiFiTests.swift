import Testing
@testable import LastreCore

@Suite struct WiFiTests {
    @Test(arguments: [
        (-30, SignalQuality.excellent), (-50, .excellent), (-51, .good), (-60, .good),
        (-61, .fair), (-70, .fair), (-71, .weak), (-95, .weak),
    ])
    func qualityThresholds(rssi: Int, expected: SignalQuality) {
        #expect(SignalQuality(rssi: rssi) == expected)
    }

    @Test(arguments: [(-95, 0.0), (-90, 0.0), (-60, 50.0), (-30, 100.0), (-20, 100.0)])
    func percentIsClamped(rssi: Int, expected: Double) {
        #expect(abs(SignalQuality.percent(rssi: rssi) - expected) < 0.001)
    }

    @Test func bandMapping() {
        #expect(WiFiBand(rawBand: 1) == .ghz2_4)
        #expect(WiFiBand(rawBand: 2) == .ghz5)
        #expect(WiFiBand(rawBand: 3) == .ghz6)
        #expect(WiFiBand(rawBand: 0) == .unknown)
        #expect(WiFiBand.ghz2_4.label == "2.4 GHz")
    }

    @Test func widthMapping() {
        #expect(WiFiChannelWidth.mhz(rawWidth: 1) == 20)
        #expect(WiFiChannelWidth.mhz(rawWidth: 2) == 40)
        #expect(WiFiChannelWidth.mhz(rawWidth: 3) == 80)
        #expect(WiFiChannelWidth.mhz(rawWidth: 4) == 160)
        #expect(WiFiChannelWidth.mhz(rawWidth: 0) == nil)
    }

    @Test func ssidResolution() {
        #expect(SSIDDisplay.resolve(status: .authorized, ssid: "Home") == .name("Home"))
        #expect(SSIDDisplay.resolve(status: .authorized, ssid: nil) == .hidden)
        #expect(SSIDDisplay.resolve(status: .authorized, ssid: "") == .hidden)
        #expect(SSIDDisplay.resolve(status: .notDetermined, ssid: nil) == .needsPermission)
        #expect(SSIDDisplay.resolve(status: .denied, ssid: nil) == .denied)
    }

    @Test func associationNeedsPowerAndSignal() {
        func snap(on: Bool, rssi: Int) -> WiFiSnapshot {
            WiFiSnapshot(powerOn: on, rssi: rssi, noise: -90, txRate: 0, channel: 1, band: .ghz2_4, width: 20, ssid: nil)
        }
        #expect(snap(on: true, rssi: -50).isAssociated)
        #expect(!snap(on: true, rssi: 0).isAssociated)
        #expect(!snap(on: false, rssi: -50).isAssociated)
    }
}
