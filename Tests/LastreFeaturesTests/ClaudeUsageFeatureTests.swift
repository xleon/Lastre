import ComposableArchitecture
import Foundation
import Testing
import LastreCore
@testable import LastreFeatures

@MainActor
struct ClaudeUsageFeatureTests {
    private let usage = ClaudeUsage(session: .init(percent: 30, resetsAt: nil), week: nil)

    private func at(_ seconds: TimeInterval) -> Date { Date(timeIntervalSince1970: 1_000 + seconds) }

    @Test func firstTickFetchesAndFills() async {
        let usage = usage
        let store = TestStore(initialState: ClaudeUsageFeature.State()) {
            ClaudeUsageFeature()
        } withDependencies: {
            $0.date.now = at(0)
            $0.claudeUsage.fetch = { .success(usage) }
        }
        await store.send(.tick) { $0.lastAttempt = self.at(0) }
        await store.receive(\.fetched) {
            $0.usage = usage
            $0.hasLoaded = true
        }
    }

    @Test func refreshesEveryFiveMinutesAfterSuccess() async {
        let usage = usage
        let store = TestStore(initialState: ClaudeUsageFeature.State()) {
            ClaudeUsageFeature()
        } withDependencies: {
            $0.date.now = at(0)
            $0.claudeUsage.fetch = { .success(usage) }
        }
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
        let store = TestStore(initialState: ClaudeUsageFeature.State()) {
            ClaudeUsageFeature()
        } withDependencies: {
            $0.date.now = at(0)
            $0.claudeUsage.fetch = { .success(usage) }
        }
        await store.send(.tick) { $0.lastAttempt = self.at(0) }
        await store.receive(\.fetched) {
            $0.usage = usage
            $0.hasLoaded = true
        }

        store.dependencies.date.now = at(300)
        store.dependencies.claudeUsage.fetch = { .failure(.failed) }
        await store.send(.tick) { $0.lastAttempt = self.at(300) }
        await store.receive(\.fetched) {
            $0.failure = .failed
            $0.lastAttemptFailed = true
        }

        store.dependencies.date.now = at(359)
        await store.send(.tick)

        store.dependencies.date.now = at(360)
        store.dependencies.claudeUsage.fetch = { .success(usage) }
        await store.send(.tick) { $0.lastAttempt = self.at(360) }
        await store.receive(\.fetched) {
            $0.failure = nil
            $0.lastAttemptFailed = false
        }
    }
}
