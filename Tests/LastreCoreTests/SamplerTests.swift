import Testing
@testable import LastreCore

@MainActor
private final class FakeSource: MetricSource {
    let samplesWhileClosed: Bool
    var samples = 0
    init(whileClosed: Bool = false) { samplesWhileClosed = whileClosed }
    func sample() async { samples += 1 }
}

@MainActor @Suite struct SamplerTests {
    @Test func openTickSamplesEverySource() async {
        let sampler = Sampler()
        let a = FakeSource(), b = FakeSource(whileClosed: true)
        sampler.register(a)
        sampler.register(b)
        sampler.isPopoverOpen = true
        await sampler.tick()
        #expect(a.samples == 1)
        #expect(b.samples == 1)
    }

    @Test func closedTickSamplesOnlyWhileClosedSources() async {
        let sampler = Sampler()
        let a = FakeSource(), b = FakeSource(whileClosed: true)
        sampler.register(a)
        sampler.register(b)
        await sampler.tick()
        #expect(a.samples == 0)
        #expect(b.samples == 1)
    }

    @Test func unregisterStopsSampling() async {
        let sampler = Sampler()
        let a = FakeSource(whileClosed: true)
        sampler.register(a)
        sampler.unregister(a)
        await sampler.tick()
        #expect(a.samples == 0)
        #expect(sampler.sourceCount == 0)
    }

    @Test func registerTwiceKeepsOneEntry() async {
        let sampler = Sampler()
        let a = FakeSource(whileClosed: true)
        sampler.register(a)
        sampler.register(a)
        await sampler.tick()
        #expect(a.samples == 1)
    }

    @Test func openingTriggersImmediateTick() async throws {
        let sampler = Sampler()
        sampler.closedInterval = .seconds(60)
        sampler.openInterval = .seconds(60)
        let a = FakeSource()
        sampler.register(a)
        sampler.start()
        try await Task.sleep(for: .milliseconds(100))
        #expect(a.samples == 0)
        sampler.isPopoverOpen = true
        try await Task.sleep(for: .milliseconds(100))
        #expect(a.samples == 1)
        sampler.stop()
    }

    @Test func loopRespectsOpenInterval() async throws {
        let sampler = Sampler()
        sampler.openInterval = .milliseconds(20)
        let a = FakeSource()
        sampler.register(a)
        sampler.isPopoverOpen = true
        sampler.start()
        try await Task.sleep(for: .milliseconds(200))
        sampler.stop()
        #expect(a.samples >= 3)
        let after = a.samples
        try await Task.sleep(for: .milliseconds(100))
        #expect(a.samples == after)
    }

    @Test func attachUnregistersOnCancellation() async throws {
        let sampler = Sampler()
        let a = FakeSource()
        let task = Task { await sampler.attach(a) }
        try await Task.sleep(for: .milliseconds(50))
        #expect(sampler.sourceCount == 1)
        task.cancel()
        await task.value
        #expect(sampler.sourceCount == 0)
    }
}
