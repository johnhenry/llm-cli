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
        let port = try freePort()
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
        let port = try freePort()
        let first = Task {
            try await ServeCommand.startServer(port: port, output: OutputHandler(mode: .json)) { CountingModel() }
        }
        defer { first.cancel() }
        _ = try await ask("ready?", port: port)

        await #expect(throws: (any Error).self) {
            try await ServeCommand.startServer(port: port, output: OutputHandler(mode: .json)) { CountingModel() }
        }
    }

    /// A port that nothing listens on: the system picks one, and it is released again.
    func freePort() throws -> UInt16 {
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)
        defer { close(descriptor) }
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = INADDR_ANY
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let result = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(descriptor, $0, length) == 0 ? getsockname(descriptor, $0, &length) : -1
            }
        }
        try #require(result == 0)
        return UInt16(bigEndian: address.sin_port)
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
