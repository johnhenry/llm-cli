import Foundation

enum OptionError: Error, LocalizedError {
    case missingValue(String)
    case invalidValue(option: String, value: String, expected: String)
    case unknown(String)

    var errorDescription: String? {
        switch self {
        case .missingValue(let option):
            return "\(option) needs a value"
        case .invalidValue(let option, let value, let expected):
            return "Invalid value '\(value)' for \(option): expected \(expected)"
        case .unknown(let option):
            return "Unknown option '\(option)'"
        }
    }
}

/// The value after the option at `index`; moves `index` onto it.
func optionValue(_ args: [String], _ index: inout Int) throws -> String {
    let option = args[index]
    index += 1
    guard index < args.count else {
        throw OptionError.missingValue(option)
    }
    return args[index]
}

extension ModelSize {
    init(_ value: String, from option: String) throws {
        guard let size = ModelSize(rawValue: value.lowercased()) else {
            throw OptionError.invalidValue(option: option, value: value, expected: "small, medium or large")
        }
        self = size
    }

    /// The size used when no --model is given: LLM_MODEL, else medium.
    static func standard(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) throws -> ModelSize {
        guard let value = environment["LLM_MODEL"], !value.isEmpty else {
            return .medium
        }
        return try ModelSize(value, from: "LLM_MODEL")
    }
}
