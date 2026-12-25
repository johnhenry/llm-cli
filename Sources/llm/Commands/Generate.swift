import Foundation

struct GenerateOptions: Equatable {
    var prompt = ""
    var file: String?
    var template: String?
    var modelSize: ModelSize = .medium
    var useContext = false

    init(_ args: [String], environment: [String: String] = ProcessInfo.processInfo.environment) throws {
        var words: [String] = []
        var model: ModelSize?

        var i = 0
        while i < args.count {
            let arg = args[i]

            switch arg {
            case "--file", "-f":
                file = try optionValue(args, &i)
            case "--template", "-t":
                template = try optionValue(args, &i)
            case "--model", "-m":
                model = try ModelSize(optionValue(args, &i), from: arg)
            case "--context", "-c":
                useContext = true
            case "--json":
                // Already handled by OutputMode.detect()
                break
            default:
                // A quoted prompt may start with a dash: "- list three fruits"
                if arg.hasPrefix("-") && !arg.contains(where: \.isWhitespace) {
                    throw OptionError.unknown(arg)
                }
                words.append(arg)
            }
            i += 1
        }

        // An unquoted prompt arrives as one argument per word
        prompt = words.joined(separator: " ")
        modelSize = try model ?? .standard(environment: environment)
    }
}

struct GenerateCommand {
    static func run(args: [String]) async {
        let output = OutputHandler()

        let options: GenerateOptions
        do {
            options = try GenerateOptions(args)
        } catch {
            output.fail(error)
            return
        }
        var prompt = options.prompt

        // Handle file input
        if let filePath = options.file {
            do {
                let url = URL(fileURLWithPath: filePath)
                prompt = try String(contentsOf: url, encoding: .utf8)
            } catch {
                output.fail(error)
                return
            }
        }

        // Piped text is the prompt, or follows the prompt if there is one:
        // cat article.txt | llm generate "Summarize this:"
        // isatty returns 0 if stdin is piped (not a terminal)
        if options.file == nil, isatty(FileHandle.standardInput.fileDescriptor) == 0,
           let stdinData = try? FileHandle.standardInput.readToEnd() {
            let stdinText = String(decoding: stdinData, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            prompt = [prompt, stdinText].filter { !$0.isEmpty }.joined(separator: "\n")
        }

        // Handle multiline input with triple quotes
        if prompt.hasPrefix("\"\"\"") && prompt.hasSuffix("\"\"\"") {
            prompt = String(prompt.dropFirst(3).dropLast(3)).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        // Load template if specified
        if let templateName = options.template {
            do {
                let templateContent = try PromptTemplates.load(named: templateName)
                prompt = templateContent + "\n" + prompt
            } catch {
                output.fail(error)
                return
            }
        }

        // Add context if requested
        if options.useContext {
            let context = await HistoryStore.shared.getContext()
            if !context.isEmpty {
                prompt = context + "\n[user]: " + prompt
            }
        }

        // Validate that we have a prompt
        if prompt.isEmpty {
            output.fail("No prompt provided. Run 'llm generate --help' for usage information.")
            return
        }

        // Generate
        do {
            let llm = try LLM(size: options.modelSize)

            if output.mode == .json {
                // Generate complete response for JSON output
                let result = try await llm.streamJSON(from: prompt)
                try output.printResult(result)
            } else {
                // Stream for human-readable output
                for try await token in llm.streamText(from: prompt) {
                    output.printStream(token)
                }
                print() // Newline at end
            }

        } catch {
            output.fail(error)
        }
    }

    static func printUsage() {
        print("""
        Usage: llm generate [options] <prompt>

        Options:
          --file, -f <path>        Read prompt from file
          --template, -t <name>    Use a prompt template
          --model, -m <size>       Model size (small, medium, large)
          --context, -c            Include conversation history
          --json                   Output in JSON format

        Multiline Input:
          Use triple quotes: llm generate \"\"\"line1
          line2
          line3\"\"\"

        Examples:
          llm generate "Explain Swift concurrency"
          llm generate -f prompt.txt
          echo "What is AI?" | llm generate
          llm generate --template summarize "Text to summarize"
          llm generate --json "Write a haiku about macOS"
        """)
    }
}
