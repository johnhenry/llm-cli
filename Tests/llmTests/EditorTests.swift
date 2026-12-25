import Foundation
import Testing
@testable import llm

@Suite struct EditorTests {
    /// An executable script in a folder with a space in its name
    func editor(_ body: String) throws -> URL {
        let directory = try temporaryDirectory().appendingPathComponent("ed dir")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let script = directory.appendingPathComponent("myed")
        try "#!/bin/sh\n\(body)\n".write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        return script
    }

    /// Runs an editor that writes its arguments, one per line, to its last argument.
    func arguments(editor: String) throws -> [String] {
        let file = try temporaryDirectory().appendingPathComponent("my template.txt")
        #expect(try Editor.open(file, editor: editor) == 0)
        let lines = try String(contentsOf: file, encoding: .utf8).split(separator: "\n").map(String.init)
        #expect(lines.last == file.path)
        return lines.dropLast()
    }

    static let listArguments = "for f; do :; done; printf '%s\\n' \"$@\" > \"$f\""

    @Test func aPathWithASpaceIsOneProgram() throws {
        #expect(try arguments(editor: editor(Self.listArguments).path) == [])
    }

    @Test func argumentsAreSplitAndQuotesWork() throws {
        let path = try editor(Self.listArguments).path
        #expect(try arguments(editor: "'\(path)' --wait -n") == ["--wait", "-n"])
    }

    /// Swift runs async code on threads that block signals, and a child
    /// inherits that unless told otherwise.
    @Test(arguments: ["INT", "TERM", "HUP", "WINCH"])
    func theEditorReceivesSignals(signal: String) async throws {
        let script = try editor("trap 'exit 42' \(signal)\nkill -\(signal) $$\nexit 0")
        #expect(try Editor.open(URL(fileURLWithPath: "/dev/null"), editor: script.path) == 42)
    }
}
