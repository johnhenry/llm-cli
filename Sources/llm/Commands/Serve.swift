import Foundation
import Network

struct ServeCommand {
    static func run(args: [String]) async {
        let output = OutputHandler()
        do {
            try await run(args: args, output: output)
        } catch {
            output.fail(error)
        }
    }

    private static func run(args: [String], output: OutputHandler) async throws {
        // Parse arguments
        var port: UInt16 = 8765
        var modelSize = try ModelSize.standard()

        var i = 0
        while i < args.count {
            let arg = args[i]

            switch arg {
            case "--port", "-p":
                port = try parsePort(optionValue(args, &i), from: arg)
            case "--model", "-m":
                modelSize = try ModelSize(optionValue(args, &i), from: arg)
            default:
                break
            }
            i += 1
        }

        output.printMessage("🧠 Starting LLM API server...")
        output.printMessage("   Model: \(modelSize.rawValue)")
        output.printMessage("   Port: \(port)")
        output.printMessage("   Endpoint: http://127.0.0.1:\(port)")
        output.printMessage("\nPress Ctrl+C to stop\n")

        let size = modelSize
        // Fail now, not on the first request, if the model is unavailable
        _ = try LLM(size: size)
        try await startServer(port: port, output: output) { try LLM(size: size) }
    }

    static func parsePort(_ value: String, from option: String) throws -> UInt16 {
        guard let port = UInt16(value), port > 0 else {
            throw OptionError.invalidValue(option: option, value: value, expected: "a port from 1 to 65535")
        }
        return port
    }

    /// Runs until the listener fails. Each request gets its own model from
    /// `makeModel`: a shared session keeps every earlier request in its context
    /// window and refuses a prompt while it is answering another one.
    static func startServer(
        port: UInt16,
        output: OutputHandler,
        makeModel: @escaping @Sendable () throws -> any TextGenerator
    ) async throws {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            throw LLMError.invalidConfiguration
        }
        let listener = try NWListener(using: .tcp, on: nwPort)

        listener.newConnectionHandler = { connection in
            connection.start(queue: .global())

            Task {
                await handleConnection(connection, output: output, makeModel: makeModel)
            }
        }

        // Runs until the listener fails, for example because the port is taken
        let states = AsyncStream<NWListener.State> { continuation in
            listener.stateUpdateHandler = { continuation.yield($0) }
        }
        defer { listener.cancel() }
        listener.start(queue: .global())

        for await state in states {
            switch state {
            case .ready:
                output.printMessage("✅ Server is ready and listening")
            case .failed(let error):
                throw error
            default:
                break
            }
        }
    }

    private static func handleConnection(
        _ connection: NWConnection,
        output: OutputHandler,
        makeModel: @Sendable () throws -> any TextGenerator
    ) async {
        do {
            let prompt: String
            switch try await receiveRequest(from: connection) {
            case .incomplete:
                // The client went away before sending the whole request
                connection.cancel()
                return
            case .invalid(let statusCode, let reason):
                sendError(reason, statusCode: statusCode, on: connection)
                return
            case .body(let body):
                prompt = body
            }

            if prompt.isEmpty {
                sendError("No prompt provided", statusCode: 400, on: connection)
                return
            }

            output.printMessage("📨 Request: \(prompt.prefix(50))...")

            // Generate response
            let result = try await makeModel().streamJSON(from: prompt)

            // Encode as JSON
            let encoder = JSONEncoder()
            encoder.outputFormatting = .prettyPrinted
            let jsonData = try encoder.encode(result)
            let jsonString = String(data: jsonData, encoding: .utf8) ?? "{}"

            // Send HTTP response
            let response = createHTTPResponse(statusCode: 200, body: jsonString)
            connection.send(content: response.data(using: .utf8), completion: .contentProcessed { _ in
                connection.cancel()
            })

            output.printMessage("✅ Response sent (\(result.elapsed)s)\n")

        } catch {
            sendError(error.localizedDescription, statusCode: 500, on: connection)
        }
    }

    private static func sendError(_ message: String, statusCode: Int, on connection: NWConnection) {
        let body = (try? JSONEncoder().encode(["error": message])).map { String(decoding: $0, as: UTF8.self) }
            ?? "{\"error\": \"An error occurred\"}"
        let response = createHTTPResponse(statusCode: statusCode, body: body)
        connection.send(content: response.data(using: .utf8), completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    /// Reads until the whole request is in, however many packets it takes.
    private static func receiveRequest(from connection: NWConnection) async throws -> HTTPRequest {
        var buffer = Data()

        while true {
            let (data, isComplete) = try await receiveChunk(from: connection)
            buffer.append(data)

            let request = HTTPRequest.parse(buffer)
            if request != .incomplete || isComplete {
                return request
            }
        }
    }

    private static func receiveChunk(from connection: NWConnection) async throws -> (Data, isComplete: Bool) {
        return try await withCheckedThrowingContinuation { continuation in
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, isComplete, error in
                if let error = error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: (data ?? Data(), isComplete))
                }
            }
        }
    }

    private static func createHTTPResponse(statusCode: Int, body: String) -> String {
        let statusText = switch statusCode {
        case 200: "OK"
        case 400: "Bad Request"
        case 411: "Length Required"
        case 413: "Payload Too Large"
        default: "Internal Server Error"
        }

        return """
        HTTP/1.1 \(statusCode) \(statusText)\r
        Content-Type: application/json\r
        Content-Length: \(body.utf8.count)\r
        Access-Control-Allow-Origin: *\r
        Connection: close\r
        \r
        \(body)
        """
    }

    static func printUsage() {
        print("""
        Usage: llm serve [options]

        Options:
          --port, -p <port>     Port to listen on (default: 8765)
          --model, -m <size>    Model size (small, medium, large)

        Examples:
          llm serve
          llm serve --port 9000
          llm serve --model large --port 8080
        """)
    }
}
