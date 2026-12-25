import Foundation
import Testing
@testable import llm

@Suite struct OptionsTests {
    func options(_ args: String..., env: [String: String] = [:]) throws -> GenerateOptions {
        try GenerateOptions(args, environment: env)
    }

    @Test func anUnquotedPromptKeepsAllItsWords() throws {
        #expect(try options("Explain", "Swift", "--json", "concurrency").prompt == "Explain Swift concurrency")
    }

    @Test func aQuotedPromptMayStartWithADash() throws {
        #expect(try options("- list three fruits").prompt == "- list three fruits")
    }

    @Test func mistakesAreErrors() {
        #expect(throws: OptionError.self) { try options("--modle", "large", "hi") }
        #expect(throws: OptionError.self) { try options("hi", "--model", "huge") }
        #expect(throws: OptionError.self) { try options("hi", "--model") }
        #expect(throws: OptionError.self) { try options("hi", env: ["LLM_MODEL": "huge"]) }
        #expect(throws: OptionError.self) { try ServeCommand.parsePort("abc", from: "--port") }
        #expect(throws: OptionError.self) { try ServeCommand.parsePort("0", from: "--port") }
    }

    @Test func theFlagWinsOverTheEnvironment() throws {
        #expect(try options("hi").modelSize == .medium)
        #expect(try options("hi", env: ["LLM_MODEL": "small"]).modelSize == .small)
        #expect(try options("hi", "-m", "large", env: ["LLM_MODEL": "small"]).modelSize == .large)
    }
}
