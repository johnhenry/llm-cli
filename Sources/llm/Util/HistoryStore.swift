import Foundation

struct Message: Codable {
    let role: String // "user" or "assistant"
    let content: String
    let timestamp: Date

    init(role: String, content: String) {
        self.role = role
        self.content = content
        self.timestamp = Date()
    }
}

struct ConversationHistory: Codable {
    var messages: [Message]

    init() {
        self.messages = []
    }
}

enum HistoryError: Error, LocalizedError {
    case notReadable(path: String, reason: String)
    case notWritable(path: String)

    var errorDescription: String? {
        switch self {
        case .notReadable(let path, let reason):
            return "The saved history in \(path) could not be read, so it is left alone and nothing is saved: \(reason)"
        case .notWritable(let path):
            return "The saved history in \(path) is read-only"
        }
    }
}

actor HistoryStore {
    static let shared = HistoryStore()

    private let historyPath: URL
    private var history = ConversationHistory()

    /// Set when a history exists that could not be read; saving would destroy it.
    private var readFailure: HistoryError?

    init(directory: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".local/share/llm")) {
        // Create history directory if it doesn't exist
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        // Follow a link here, because an atomic save would replace the link itself
        self.historyPath = Self.followingLinks(directory.appendingPathComponent("history.json"))

        // Load existing history or create new
        let data: Data
        do {
            data = try Data(contentsOf: historyPath)
        } catch CocoaError.fileReadNoSuchFile {
            return
        } catch {
            let failure = HistoryError.notReadable(path: historyPath.path, reason: error.localizedDescription)
            self.readFailure = failure
            print("Warning: \(failure.localizedDescription)", to: &stderrStream)
            return
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let loaded = try? decoder.decode(ConversationHistory.self, from: data) {
            self.history = loaded
            return
        }

        // Damaged: keep a copy, because the next save replaces the file
        do {
            let backup = Self.unusedBackupPath(for: historyPath)
            try FileManager.default.moveItem(at: historyPath, to: backup)
            print("Warning: Could not read the saved history; moved it to \(backup.path)", to: &stderrStream)
        } catch {
            let failure = HistoryError.notReadable(path: historyPath.path, reason: error.localizedDescription)
            self.readFailure = failure
            print("Warning: \(failure.localizedDescription)", to: &stderrStream)
        }
    }

    private static func followingLinks(_ url: URL) -> URL {
        var url = url
        // Not resolvingSymlinksInPath: the target need not exist yet
        for _ in 0..<32 {
            guard let target = try? FileManager.default.destinationOfSymbolicLink(atPath: url.path) else { break }
            url = URL(fileURLWithPath: target, relativeTo: url.deletingLastPathComponent()).absoluteURL
        }
        return url
    }

    private static func unusedBackupPath(for url: URL) -> URL {
        let first = url.appendingPathExtension("unreadable")
        var backup = first
        var number = 2
        while FileManager.default.fileExists(atPath: backup.path) {
            backup = first.appendingPathExtension("\(number)")
            number += 1
        }
        return backup
    }

    func addMessage(role: String, content: String) async {
        history.messages.append(Message(role: role, content: content))
        // Already reported when the history was loaded
        guard readFailure == nil else { return }

        do {
            try save()
        } catch {
            print("Warning: Failed to save history: \(error.localizedDescription)", to: &stderrStream)
        }
    }

    func getMessages() async -> [Message] {
        return history.messages
    }

    func getContext() async -> String {
        return history.messages.map { "[\($0.role)]: \($0.content)" }.joined(separator: "\n")
    }

    /// Forgets the conversation; throws if the saved history could not be cleared.
    func clear() async throws {
        history.messages = []
        try save()
    }

    private func save() throws {
        if let readFailure {
            throw readFailure
        }
        // An atomic save needs no permission on the file itself, so ask
        let files = FileManager.default
        if files.fileExists(atPath: historyPath.path), !files.isWritableFile(atPath: historyPath.path) {
            throw HistoryError.notWritable(path: historyPath.path)
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(history).write(to: historyPath, options: .atomic)
    }
}
