import Foundation
import Testing
@testable import llm

/// Records the prompts it gets; fails on the prompts listed in `failOn`.
final class FakeModel: TextGenerator, @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [String] = []
    let failOn: Set<String>

    init(failOn: Set<String> = []) { self.failOn = failOn }

    var prompts: [String] { lock.withLock { recorded } }

    func streamText(from prompt: String) -> AsyncThrowingStream<String, Error> {
        lock.withLock { recorded.append(prompt) }
        return AsyncThrowingStream { continuation in
            if failOn.contains(prompt) {
                continuation.finish(throwing: LLMError.contextWindowExceeded)
            } else {
                continuation.yield("re: ")
                continuation.yield(prompt)
                continuation.finish()
            }
        }
    }
}

func temporaryDirectory() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("llm-tests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

@Suite struct ChatTests {
    /// Runs a chat over `lines`; input ends after the last one.
    func chat(_ lines: [String], history: HistoryStore, failOn: Set<String> = []) async throws -> [FakeModel] {
        var models: [FakeModel] = []
        var remaining = lines[...]
        try await ChatCommand.converse(
            history: history,
            output: OutputHandler(mode: .human),
            makeModel: {
                let model = FakeModel(failOn: failOn)
                models.append(model)
                return model
            },
            readInput: { remaining.popFirst() }
        )
        return models
    }

    @Test(.timeLimit(.minutes(1)))
    func endOfInputEndsTheChat() async throws {
        let models = try await chat([], history: HistoryStore(directory: temporaryDirectory()))
        #expect(models.count == 1)
    }

    @Test func laterMessagesDoNotResendTheConversation() async throws {
        let models = try await chat(["one", "", "two", "exit"], history: HistoryStore(directory: temporaryDirectory()))
        #expect(models[0].prompts == ["one", "two"])
    }

    @Test func savedHistoryGoesWithTheFirstMessageOnly() async throws {
        let history = HistoryStore(directory: try temporaryDirectory())
        await history.addMessage(role: "user", content: "hi")
        await history.addMessage(role: "assistant", content: "hello")
        let models = try await chat(["one", "two"], history: history)
        #expect(models[0].prompts == ["[user]: hi\n[assistant]: hello\n[user]: one", "two"])
    }

    @Test func clearStartsANewModelSession() async throws {
        let history = HistoryStore(directory: try temporaryDirectory())
        let models = try await chat(["secret", "clear", "what did I say?"], history: history)
        #expect(models.map(\.prompts) == [["secret"], ["what did I say?"]])
        #expect(await history.getMessages().map(\.content) == ["what did I say?", "re: what did I say?"])
    }

    @Test func aFailedMessageKeepsTheChatOpenAndOutOfHistory() async throws {
        let history = HistoryStore(directory: try temporaryDirectory())
        let models = try await chat(["bad", "good"], history: history, failOn: ["bad"])
        #expect(models[0].prompts == ["bad", "good"])
        #expect(await history.getMessages().map(\.content) == ["good", "re: good"])
    }
}
