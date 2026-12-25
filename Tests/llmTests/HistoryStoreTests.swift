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

    static let old = Data(#"{"messages":[{"role":"user","content":"OLD","timestamp":"2025-01-01T00:00:00Z"}]}"#.utf8)

    func setPermissions(_ mode: Int, _ file: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: file.path)
    }

    func permissions(_ file: URL) throws -> Int? {
        try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int
    }

    @Test(arguments: [0o000, 0o444])
    func aFileWithoutPermissionIsNeverReplaced(mode: Int) async throws {
        let file = try temporaryDirectory().appendingPathComponent("history.json")
        try Self.old.write(to: file)
        try setPermissions(mode, file)

        let store = HistoryStore(directory: file.deletingLastPathComponent())
        await store.addMessage(role: "user", content: "new")
        await #expect(throws: (any Error).self) { try await store.clear() }

        try setPermissions(0o600, file)
        #expect(try Data(contentsOf: file) == Self.old)
    }

    @Test func savingKeepsTheFilePermissions() async throws {
        let file = try temporaryDirectory().appendingPathComponent("history.json")
        try Self.old.write(to: file)
        try setPermissions(0o600, file)
        await HistoryStore(directory: file.deletingLastPathComponent()).addMessage(role: "user", content: "new")
        #expect(try permissions(file) == 0o600)
    }

    @Test func aLinkIsFollowedAndKept() async throws {
        let target = try temporaryDirectory().appendingPathComponent("real.json")
        let directory = try temporaryDirectory()
        let link = directory.appendingPathComponent("history.json")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)

        // The target does not exist yet
        await HistoryStore(directory: directory).addMessage(role: "user", content: "first")
        #expect(String(decoding: try Data(contentsOf: target), as: UTF8.self).contains("first"))

        try await HistoryStore(directory: directory).clear()
        #expect(!String(decoding: try Data(contentsOf: target), as: UTF8.self).contains("first"))
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link.path) == target.path)
    }

    @Test func everyDamagedFileIsKept() async throws {
        let directory = try temporaryDirectory()
        for text in ["first", "second", "third"] {
            try Data(text.utf8).write(to: directory.appendingPathComponent("history.json"))
            _ = HistoryStore(directory: directory)
        }
        let kept = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .map { String(decoding: try Data(contentsOf: $0), as: UTF8.self) }
        #expect(kept.sorted() == ["first", "second", "third"])
    }
}
