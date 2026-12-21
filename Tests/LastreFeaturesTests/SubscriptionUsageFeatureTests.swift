import ComposableArchitecture
import Foundation
import Testing
import LastreCore
@testable import LastreFeatures

@MainActor
struct SubscriptionUsageFeatureTests {
    private let usage = SubscriptionUsage(windows: [.init(percent: 30, resetsAt: nil, durationMinutes: 300)])

    private func at(_ seconds: TimeInterval) -> Date { Date(timeIntervalSince1970: 1_000 + seconds) }

    private func makeStore(
        fetch: @escaping @Sendable (Agent) async -> Result<SubscriptionUsage, UsageFailure>
    ) -> TestStoreOf<SubscriptionUsageFeature> {
        TestStore(initialState: SubscriptionUsageFeature.State(agent: .claude)) {
            SubscriptionUsageFeature()
        } withDependencies: {
            $0.date.now = at(0)
            $0.subscriptionUsage.fetch = fetch
        }
    }

    @Test func firstTickFetchesTheStateAgentAndFills() async {
        let usage = usage
        let asked = LockIsolated<[Agent]>([])
        let store = makeStore { agent in
            asked.withValue { $0.append(agent) }
            return .success(usage)
        }
        #expect(!store.state.isShown)
        await store.send(.tick) { $0.lastAttempt = self.at(0) }
        await store.receive(\.fetched) {
            $0.usage = usage
            $0.hasLoaded = true
        }
        #expect(asked.value == [.claude])
        #expect(store.state.isShown)
    }

    @Test func refreshesEveryFiveMinutesAfterSuccess() async {
        let usage = usage
        let store = makeStore { _ in .success(usage) }
        await store.send(.tick) { $0.lastAttempt = self.at(0) }
        await store.receive(\.fetched) {
            $0.usage = usage
            $0.hasLoaded = true
        }
        store.dependencies.date.now = at(299)
        await store.send(.tick)
        store.dependencies.date.now = at(300)
        await store.send(.tick) { $0.lastAttempt = self.at(300) }
        await store.receive(\.fetched)
    }

    @Test func failureKeepsUsageAndRetriesAfterSixtySeconds() async {
        let usage = usage
        let store = makeStore { _ in .success(usage) }
        await store.send(.tick) { $0.lastAttempt = self.at(0) }
        await store.receive(\.fetched) {
            $0.usage = usage
            $0.hasLoaded = true
        }

        store.dependencies.date.now = at(300)
        store.dependencies.subscriptionUsage.fetch = { _ in .failure(.failed) }
        await store.send(.tick) { $0.lastAttempt = self.at(300) }
        await store.receive(\.fetched) {
            $0.failure = .failed
            $0.lastAttemptFailed = true
        }
        #expect(store.state.usage == usage)
        #expect(store.state.isShown)

        store.dependencies.date.now = at(359)
        await store.send(.tick)

        store.dependencies.date.now = at(360)
        store.dependencies.subscriptionUsage.fetch = { _ in .success(usage) }
        await store.send(.tick) { $0.lastAttempt = self.at(360) }
        await store.receive(\.fetched) {
            $0.failure = nil
            $0.lastAttemptFailed = false
        }
    }

    @Test func notInstalledStaysHiddenAndDoesNotRetryAfterSixtySeconds() async {
        let reads = LockIsolated(0)
        let store = makeStore { _ in
            reads.withValue { $0 += 1 }
            return .failure(.notInstalled)
        }
        await store.send(.tick) { $0.lastAttempt = self.at(0) }
        await store.receive(\.fetched) {
            $0.failure = .notInstalled
            $0.hasLoaded = true
        }
        #expect(!store.state.isShown)

        store.dependencies.date.now = at(60)
        await store.send(.tick)
        store.dependencies.date.now = at(299)
        await store.send(.tick)
        #expect(reads.value == 1)

        store.dependencies.date.now = at(300)
        await store.send(.tick) { $0.lastAttempt = self.at(300) }
        await store.receive(\.fetched)
        #expect(reads.value == 2)
    }

    @Test func noSubscriptionAfterHavingDataHidesAndClearsIt() async {
        let usage = usage
        let store = makeStore { _ in .success(usage) }
        await store.send(.tick) { $0.lastAttempt = self.at(0) }
        await store.receive(\.fetched) {
            $0.usage = usage
            $0.hasLoaded = true
        }
        #expect(store.state.isShown)

        store.dependencies.date.now = at(300)
        store.dependencies.subscriptionUsage.fetch = { _ in .failure(.noSubscription) }
        await store.send(.tick) { $0.lastAttempt = self.at(300) }
        await store.receive(\.fetched) {
            $0.usage = nil
            $0.failure = .noSubscription
        }
        #expect(!store.state.isShown)
    }

    @Test func failedWithoutDataIsShown() async {
        let store = makeStore { _ in .failure(.failed) }
        await store.send(.tick) { $0.lastAttempt = self.at(0) }
        await store.receive(\.fetched) {
            $0.failure = .failed
            $0.hasLoaded = true
            $0.lastAttemptFailed = true
        }
        #expect(store.state.usage == nil)
        #expect(store.state.isShown)
    }
}
