import Foundation
import Testing
@testable import llm

@Suite struct ServeTests {
    /// Answers with the number of prompts this instance has seen.
    final class CountingModel: TextGenerator, @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0

        func streamText(from prompt: String) -> AsyncThrowingStream<String, Error> {
            let seen = lock.withLock { count += 1; return count }
            return AsyncThrowingStream { $0.yield("\(prompt) \(seen)"); $0.finish() }
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func everyRequestGetsAFreshModel() async throws {
        let port: UInt16 = 18931
        let server = Task {
            try await ServeCommand.startServer(port: port, output: OutputHandler(mode: .json)) { CountingModel() }
        }
        defer { server.cancel() }

        #expect(try await ask("first", port: port) == "first 1")
        #expect(try await ask("second", port: port) == "second 1")
        let long = String(repeating: "word ", count: 40_000) + "end"
        #expect(try await ask(long, port: port) == long + " 1")
    }

    @Test(.timeLimit(.minutes(1)))
    func aTakenPortIsAnError() async throws {
        let port: UInt16 = 18932
        let first = Task {
            try await ServeCommand.startServer(port: port, output: OutputHandler(mode: .json)) { CountingModel() }
        }
        defer { first.cancel() }
        _ = try await ask("ready?", port: port)

        await #expect(throws: (any Error).self) {
            try await ServeCommand.startServer(port: port, output: OutputHandler(mode: .json)) { CountingModel() }
        }
    }

    func ask(_ prompt: String, port: UInt16) async throws -> String {
        var request = URLRequest(url: URL(string: "http://127.0.0.1:\(port)")!)
        request.httpMethod = "POST"
        request.httpBody = Data(prompt.utf8)
        for _ in 0..<50 {
            do {
                let (data, _) = try await URLSession.shared.data(for: request)
                return try JSONDecoder().decode(GenerationResult.self, from: data).text
            } catch let error as URLError where error.code == .cannotConnectToHost {
                try await Task.sleep(for: .milliseconds(100)) // still starting
            }
        }
        throw URLError(.cannotConnectToHost)
    }
}
