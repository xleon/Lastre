import Foundation
import Testing
@testable import LastreCore

struct LineSessionTests {
    @Test func echoesLinesThroughCat() async throws {
        let session = try ProcessLineRunner().start(URL(fileURLWithPath: "/bin/cat"), [])
        defer { session.close() }
        try session.send("first")
        #expect(await session.nextLine() == "first")
        try session.send(#"{"id":2}"#)
        #expect(await session.nextLine() == #"{"id":2}"#)
    }

    @Test func endsWhenTheChildCloses() async throws {
        let session = try ProcessLineRunner().start(URL(fileURLWithPath: "/bin/cat"), [])
        try session.send("last")
        session.close()
        // After close there is nothing more, and closing again is harmless.
        _ = await session.nextLine()
        #expect(await session.nextLine() == nil)
        session.close()
    }

    @Test func aMissingExecutableFailsToStart() {
        #expect(throws: CommandError.self) {
            try ProcessLineRunner().start(URL(fileURLWithPath: "/nonexistent/codex"), [])
        }
    }
}
