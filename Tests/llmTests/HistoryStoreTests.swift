import Foundation
import Testing
@testable import llm

@Suite struct HistoryStoreTests {
    @Test func historyIsReadBack() async throws {
        let directory = try temporaryDirectory()
        await HistoryStore(directory: directory).addMessage(role: "user", content: "hi")
        #expect(await HistoryStore(directory: directory).getMessages().map(\.content) == ["hi"])
    }

    @Test func anUnreadableFileIsKept() async throws {
        let directory = try temporaryDirectory()
        let broken = Data("{\"messages\": [{\"role\": \"user\", \"cont".utf8)
        try broken.write(to: directory.appendingPathComponent("history.json"))

        let store = HistoryStore(directory: directory)
        await store.addMessage(role: "user", content: "new")

        #expect(try Data(contentsOf: directory.appendingPathComponent("history.json.unreadable")) == broken)
        #expect(await HistoryStore(directory: directory).getMessages().map(\.content) == ["new"])
    }
}
