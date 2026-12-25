import Foundation

enum OutputMode {
    case human
    case json

    static func detect() -> OutputMode {
        // Check --json flag
        if CommandLine.arguments.contains("--json") {
            return .json
        }

        // Check LLM_OUTPUT environment variable
        if let envOutput = ProcessInfo.processInfo.environment["LLM_OUTPUT"],
           envOutput.lowercased() == "json" {
            return .json
        }

        return .human
    }
}

/// What the process exits with; set when a command reports that it failed.
nonisolated(unsafe) var exitStatus: Int32 = 0

struct OutputHandler {
    let mode: OutputMode

    init(mode: OutputMode = .detect()) {
        self.mode = mode
    }

    func printStream(_ text: String) {
        switch mode {
        case .human:
            print(text, terminator: "")
            fflush(stdout)
        case .json:
            // For streaming in JSON mode, we'll buffer
            break
        }
    }

    func printResult(_ result: GenerationResult) throws {
        switch mode {
        case .human:
            print(result.text)
        case .json:
            let encoder = JSONEncoder()
            encoder.outputFormatting = .prettyPrinted
            let data = try encoder.encode(result)
            if let jsonString = String(data: data, encoding: .utf8) {
                print(jsonString)
            }
        }
    }

    /// Reports why the command failed and makes the process exit with status 1.
    func fail(_ message: String) {
        exitStatus = 1
        printError(message)
    }

    func fail(_ error: Error) {
        fail(error.localizedDescription)
    }

    /// Reports a problem the command can carry on after.
    func printError(_ error: Error) {
        printError(error.localizedDescription)
    }

    func printError(_ message: String) {
        switch mode {
        case .human:
            print("Error: \(message)", to: &stderrStream)
        case .json:
            let errorDict: [String: String] = ["error": message]
            if let data = try? JSONEncoder().encode(errorDict),
               let jsonString = String(data: data, encoding: .utf8) {
                print(jsonString)
            }
        }
    }

    func printMessage(_ message: String) {
        switch mode {
        case .human:
            print(message)
        case .json:
            // Skip informational messages in JSON mode
            break
        }
    }
}

// Helper for stderr
struct StderrOutputStream: TextOutputStream {
    mutating func write(_ string: String) {
        fputs(string, stderr)
    }
}

nonisolated(unsafe) var stderrStream = StderrOutputStream()
