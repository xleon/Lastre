import Foundation
import Testing
@testable import LastreCore

struct CodexUsageParserTests {
    private func parse(_ json: String) -> Result<SubscriptionUsage, UsageFailure> {
        CodexUsageParser.parse(Data(json.utf8))
    }

    private func isChatGPT(_ json: String) -> Result<Bool, UsageFailure> {
        CodexUsageParser.isChatGPTAccount(Data(json.utf8))
    }

    private func limits(primary: String, secondary: String) -> String {
        #"{"id":3,"result":{"rateLimits":{"limitId":"codex","primary":\#(primary),"secondary":\#(secondary),"credits":null}}}"#
    }

    @Test func showsBothWindowsOfAPaidPlan() throws {
        let result = parse(limits(
            primary: #"{"usedPercent":64,"windowDurationMins":300,"resetsAt":1900000000}"#,
            secondary: #"{"usedPercent":23,"windowDurationMins":10080,"resetsAt":1900500000}"#))
        let windows = try result.get().windows
        #expect(windows.map(\.percent) == [64, 23])
        #expect(windows.map(\.kind) == [.session, .week])
        #expect(windows[0].resetsAt == Date(timeIntervalSince1970: 1_900_000_000))
    }

    @Test func showsTheSingleThirtyDayWindowOfTheFreePlan() throws {
        let windows = try parse(limits(
            primary: #"{"usedPercent":19,"windowDurationMins":43200,"resetsAt":1799891482}"#, secondary: "null")).get().windows
        #expect(windows.count == 1)
        #expect(windows[0].kind == .month)
        #expect(windows[0].resetStyle == .date)
    }

    @Test func aMissingResetDateIsKept() throws {
        let windows = try parse(limits(
            primary: #"{"usedPercent":5,"windowDurationMins":300,"resetsAt":null}"#, secondary: "null")).get().windows
        #expect(windows.count == 1)
        #expect(windows[0].resetsAt == nil)
    }

    @Test func dropsWindowsWithoutALength() throws {
        let windows = try parse(limits(
            primary: #"{"usedPercent":5,"windowDurationMins":null,"resetsAt":null}"#,
            secondary: #"{"usedPercent":7,"windowDurationMins":10080,"resetsAt":null}"#)).get().windows
        #expect(windows.map(\.percent) == [7])
    }

    @Test func noWindowsMeansNoSubscription() {
        #expect(parse(limits(primary: "null", secondary: "null")) == .failure(.noSubscription))
        #expect(parse(limits(primary: #"{"usedPercent":5,"windowDurationMins":null}"#, secondary: "null"))
            == .failure(.noSubscription))
    }

    @Test func aJSONRPCErrorFails() {
        #expect(parse(#"{"id":3,"error":{"code":-32600,"message":"not signed in"}}"#) == .failure(.failed))
        #expect(isChatGPT(#"{"id":2,"error":{"code":-32600,"message":"x"}}"#) == .failure(.failed))
    }

    @Test func garbageFails() {
        #expect(parse("not json at all") == .failure(.failed))
        #expect(parse("") == .failure(.failed))
        #expect(parse(#"{"id":3,"result":{}}"#) == .failure(.failed))
        #expect(isChatGPT("garbage") == .failure(.failed))
        #expect(isChatGPT(#"{"id":2,"result":{}}"#) == .failure(.failed))
    }

    @Test func onlyAChatGPTAccountHasASubscription() {
        #expect(isChatGPT(#"{"id":2,"result":{"account":{"type":"chatgpt","email":"a@b.c","planType":"plus"},"requiresOpenaiAuth":true}}"#)
            == .success(true))
        #expect(isChatGPT(#"{"id":2,"result":{"account":null,"requiresOpenaiAuth":true}}"#) == .success(false))
        #expect(isChatGPT(#"{"id":2,"result":{"account":{"type":"apiKey"},"requiresOpenaiAuth":true}}"#) == .success(false))
        #expect(isChatGPT(#"{"id":2,"result":{"account":{"type":"amazonBedrock"}}}"#) == .success(false))
    }
}
