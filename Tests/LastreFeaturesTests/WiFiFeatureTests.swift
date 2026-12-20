import ComposableArchitecture
import LastreCore
import Testing

@testable import LastreFeatures

@MainActor
@Suite struct WiFiFeatureTests {
    private func snapshot(rssi: Int = -58, ssid: String? = nil, powerOn: Bool = true) -> WiFiSnapshot {
        WiFiSnapshot(
            powerOn: powerOn, rssi: rssi, noise: -92, txRate: 866, channel: 44,
            band: .ghz5, width: 80, ssid: ssid
        )
    }

    @Test func associatedSampleAppendsPercent() async {
        let store = TestStore(initialState: WiFiFeature.State()) { WiFiFeature() }
        let sample = snapshot()
        await store.send(.sampled(sample, .notDetermined)) {
            $0.snapshot = sample
            $0.history.append(SignalQuality.percent(rssi: -58))
        }
        #expect(store.state.history.values.count == 1)
        #expect(store.state.ssid == .needsPermission)
    }

    @Test func notAssociatedSampleSkipsHistory() async {
        let store = TestStore(initialState: WiFiFeature.State()) { WiFiFeature() }
        let sample = snapshot(rssi: 0)
        await store.send(.sampled(sample, .notDetermined)) { $0.snapshot = sample }
        #expect(store.state.history.values.isEmpty)
    }

    @Test func noInterfaceHidesTheSection() async {
        let store = TestStore(initialState: WiFiFeature.State()) { WiFiFeature() }
        await store.send(.sampled(nil, .notDetermined)) { $0.hasInterface = false }
    }

    @Test func authorizedWithNameShowsIt() async {
        let store = TestStore(initialState: WiFiFeature.State()) { WiFiFeature() }
        let sample = snapshot(ssid: "Home")
        await store.send(.sampled(sample, .authorized)) {
            $0.snapshot = sample
            $0.location = .authorized
            $0.history.append(SignalQuality.percent(rssi: -58))
        }
        #expect(store.state.ssid == .name("Home"))
    }

    @Test func deniedShowsDenied() async {
        let store = TestStore(initialState: WiFiFeature.State()) { WiFiFeature() }
        let sample = snapshot()
        await store.send(.sampled(sample, .denied)) {
            $0.snapshot = sample
            $0.location = .denied
            $0.history.append(SignalQuality.percent(rssi: -58))
        }
        #expect(store.state.ssid == .denied)
    }

    @Test func setExpanded() async {
        let store = TestStore(initialState: WiFiFeature.State()) { WiFiFeature() }
        await store.send(.setExpanded(true)) { $0.isExpanded = true }
    }

    @Test func showNetworkNameRequestsPermission() async {
        let requested = LockIsolated(0)
        let store = TestStore(initialState: WiFiFeature.State()) {
            WiFiFeature()
        } withDependencies: {
            $0.location.request = { requested.withValue { $0 += 1 } }
        }
        await store.send(.showNetworkNameTapped)
        await store.finish()
        #expect(requested.value == 1)
    }

    @Test func tickReadsBothClients() async {
        let sample = snapshot(ssid: "Home")
        let store = TestStore(initialState: WiFiFeature.State()) {
            WiFiFeature()
        } withDependencies: {
            $0.wifi.read = { sample }
            $0.location.status = { .authorized }
        }
        await store.send(.tick)
        await store.receive(\.sampled) {
            $0.snapshot = sample
            $0.location = .authorized
            $0.history.append(SignalQuality.percent(rssi: -58))
        }
    }
}
