import Foundation
import FoundationModels

enum ModelSize: String {
    case small = "small"
    case medium = "medium"
    case large = "large"

    var systemModel: SystemLanguageModel {
        // All sizes currently map to default model
        // Future: could support specialized models
        return SystemLanguageModel.default
    }
}

struct GenerationResult: Codable {
    let tokens: [String]
    let text: String
    let elapsed: Double
}

enum LLMError: Error, LocalizedError {
    case modelNotAvailable(String)
    case generationFailed(String)
    case invalidConfiguration
    case contextWindowExceeded

    var errorDescription: String? {
        switch self {
        case .modelNotAvailable(let reason):
            return "Model not available: \(reason)"
        case .generationFailed(let reason):
            return "Generation failed: \(reason)"
        case .invalidConfiguration:
            return "Invalid configuration"
        case .contextWindowExceeded:
            return "Context window exceeded. Try clearing history with 'llm history --clear' or use a shorter prompt."
        }
    }
}

/// What `current` adds to `previous`, two snapshots of a growing text.
///
/// Compares Unicode scalars, not characters: new text can join the last
/// character ("👨" growing into "👨‍👩‍👧"), which leaves the character count as it was.
func newText(in current: String, after previous: String) -> String {
    String(String.UnicodeScalarView(current.unicodeScalars.dropFirst(previous.unicodeScalars.count)))
}

/// Anything that can answer a prompt. `LLM` is the real one; tests use fakes.
protocol TextGenerator: Sendable {
    func streamText(from prompt: String) -> AsyncThrowingStream<String, Error>
}

extension TextGenerator {
    func streamJSON(from prompt: String) async throws -> GenerationResult {
        let startTime = Date()
        var tokens: [String] = []
        var fullText = ""

        for try await token in streamText(from: prompt) {
            tokens.append(token)
            fullText += token
        }

        let elapsed = Date().timeIntervalSince(startTime)
        return GenerationResult(tokens: tokens, text: fullText.trimmingCharacters(in: .whitespaces), elapsed: elapsed)
    }
}

final class LLM: TextGenerator, @unchecked Sendable {
    let size: ModelSize
    private let session: LanguageModelSession
    private let customTools: [any Tool]

    init(size: ModelSize = .medium, instructions: String? = nil, tools: [any Tool] = []) throws {
        self.size = size
        self.customTools = tools

        let model = size.systemModel

        // Check availability
        switch model.availability {
        case .available:
            break
        case .unavailable(let reason):
            switch reason {
            case .deviceNotEligible:
                throw LLMError.modelNotAvailable("Device not eligible for Foundation Models")
            case .appleIntelligenceNotEnabled:
                throw LLMError.modelNotAvailable("Apple Intelligence is not enabled")
            case .modelNotReady:
                throw LLMError.modelNotAvailable("Model is not ready yet")
            @unknown default:
                throw LLMError.modelNotAvailable("Model unavailable: \(reason)")
            }
        }

        // Create session with optional instructions
        if let instructions = instructions {
            self.session = LanguageModelSession(
                model: model,
                tools: tools,
                instructions: { instructions }
            )
        } else {
            self.session = LanguageModelSession(model: model, tools: tools)
        }
    }

    func generateText(from prompt: String, temperature: Double = 0.7) async throws -> String {
        do {
            let options = GenerationOptions(temperature: temperature)
            let response = try await session.respond(to: prompt, options: options)
            return response.content
        } catch {
            throw LLMError.generationFailed(error.localizedDescription)
        }
    }

    nonisolated func streamText(from prompt: String) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            Task {
                do {
                    let stream = session.streamResponse(to: prompt)
                    var lastContent = ""

                    for try await partialResponse in stream {
                        let currentContent = partialResponse.content
                        // Yield only the new content (delta)
                        let newContent = newText(in: currentContent, after: lastContent)
                        if !newContent.isEmpty {
                            continuation.yield(newContent)
                            lastContent = currentContent
                        }
                    }

                    continuation.finish()
                } catch {
                    // Check for context window errors
                    let errorMessage = error.localizedDescription.lowercased()
                    if errorMessage.contains("context") &&
                       (errorMessage.contains("window") || errorMessage.contains("size") || errorMessage.contains("length")) {
                        continuation.finish(throwing: LLMError.contextWindowExceeded)
                    } else {
                        continuation.finish(throwing: error)
                    }
                }
            }
        }
    }

    func getTools() -> [any Tool] {
        return customTools
    }

    func prewarm() {
        session.prewarm()
    }
}
