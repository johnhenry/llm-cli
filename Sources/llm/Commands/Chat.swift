import Foundation

struct ChatCommand {
    static func run(args: [String]) async {
        let output = OutputHandler()

        // Parse arguments
        var modelSize: ModelSize = .medium

        // Check for default model from environment
        if let envModel = ProcessInfo.processInfo.environment["LLM_MODEL"] {
            modelSize = ModelSize(rawValue: envModel) ?? .medium
        }

        var i = 0
        while i < args.count {
            let arg = args[i]

            switch arg {
            case "--model", "-m":
                i += 1
                if i < args.count {
                    modelSize = ModelSize(rawValue: args[i]) ?? .medium
                }
            case "--clear":
                await HistoryStore.shared.clear()
                output.printMessage("💬 Conversation history cleared")
                return
            default:
                break
            }
            i += 1
        }

        output.printMessage("💬 Chat mode started. Type 'exit' or 'quit' to end, 'clear' to reset history.\n")

        do {
            let size = modelSize
            try await converse(
                history: .shared,
                output: output,
                makeModel: { try LLM(size: size) },
                readInput: { readLine() }
            )
        } catch {
            output.printError(error)
        }
    }

    /// Runs the chat loop until the user exits or input ends.
    ///
    /// The model session keeps its own transcript, so saved history is only
    /// sent with the first message of a session; resending it every turn would
    /// store the whole conversation in the context window again each time.
    static func converse(
        history: HistoryStore,
        output: OutputHandler,
        makeModel: () throws -> any TextGenerator,
        readInput: () -> String?
    ) async throws {
        var llm = try makeModel()
        var isFirstMessage = true

        while true {
            print("You: ", terminator: "")
            guard let userInput = readInput() else {
                // End of input (Ctrl-D or a closed pipe)
                print()
                break
            }

            // Check for special commands
            let trimmed = userInput.trimmingCharacters(in: .whitespaces).lowercased()
            if trimmed.isEmpty {
                continue
            }

            if trimmed == "exit" || trimmed == "quit" {
                output.printMessage("\n👋 Goodbye!")
                break
            }

            if trimmed == "clear" {
                await history.clear()
                // A new session, because the old one still remembers everything
                llm = try makeModel()
                isFirstMessage = true
                output.printMessage("💬 Conversation history cleared\n")
                continue
            }

            var prompt = userInput
            if isFirstMessage {
                let context = await history.getContext()
                if !context.isEmpty {
                    prompt = context + "\n[user]: " + userInput
                }
            }

            print("Assistant: ", terminator: "")
            var responseText = ""

            do {
                for try await token in llm.streamText(from: prompt) {
                    print(token, terminator: "")
                    fflush(stdout)
                    responseText += token
                }
            } catch {
                // Keep the chat open so the user can rephrase or type 'clear'
                print()
                output.printError(error)
                continue
            }
            print("\n")
            isFirstMessage = false

            await history.addMessage(role: "user", content: userInput)
            await history.addMessage(role: "assistant", content: responseText.trimmingCharacters(in: .whitespaces))
        }
    }

    static func printUsage() {
        print("""
        Usage: llm chat [options]

        Options:
          --model, -m <size>    Model size (small, medium, large)
          --clear               Clear conversation history and exit

        Interactive commands:
          exit, quit            Exit chat mode
          clear                 Clear conversation history

        Examples:
          llm chat
          llm chat --model large
          llm chat --clear
        """)
    }
}
