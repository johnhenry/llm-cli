import Foundation

struct PromptTemplates {
    static let templatesDir: URL = {
        // Check for templates in project directory first
        let currentDir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let projectTemplates = currentDir.appendingPathComponent("Templates")

        if FileManager.default.fileExists(atPath: projectTemplates.path) {
            return projectTemplates
        }

        // Fall back to system templates
        return URL(fileURLWithPath: "/usr/local/share/llm-cli/templates")
    }()

    /// The file for a template; the name may be given with or without ".txt".
    static func url(named name: String) -> URL {
        templatesDir.appendingPathComponent(name.hasSuffix(".txt") ? name : "\(name).txt")
    }

    static func load(named name: String) throws -> String {
        let templateURL = url(named: name)

        guard FileManager.default.fileExists(atPath: templateURL.path) else {
            throw TemplateError.notFound(name)
        }

        return try String(contentsOf: templateURL, encoding: .utf8)
    }

    static func list() -> [String] {
        guard let contents = try? FileManager.default.contentsOfDirectory(atPath: templatesDir.path) else {
            return []
        }

        return contents
            .filter { $0.hasSuffix(".txt") }
            .map { String($0.dropLast(4)) }
            .sorted()
    }

    static func exists(named name: String) -> Bool {
        return FileManager.default.fileExists(atPath: url(named: name).path)
    }
}

enum TemplateError: Error, LocalizedError {
    case notFound(String)

    var errorDescription: String? {
        switch self {
        case .notFound(let name):
            return "Template '\(name)' not found in \(PromptTemplates.templatesDir.path)"
        }
    }
}
