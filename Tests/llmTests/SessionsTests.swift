import Foundation
import Testing
@testable import llm

@Suite struct SessionsTests {
    @Test func commandLinesAreClassifiedByTheirCommand() {
        #expect(Session.kind(of: ["serve"]) == .server(port: "8765"))
        #expect(Session.kind(of: ["s", "-p", "9000"]) == .server(port: "9000"))
        #expect(Session.kind(of: ["c"]) == .chat)
        #expect(Session.kind(of: ["run", "large"]) == .chat)
        #expect(Session.kind(of: ["g", "explain llm serve"]) == .generate)
        #expect(Session.kind(of: ["ps"]) == nil)
        #expect(Session.kind(of: []) == nil)
    }

    @Test func readsTheArgumentsOfAProcess() throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sleep")
        process.arguments = ["30", "0"]
        try process.run()
        defer { process.terminate() }

        let line = try #require(Session.commandLine(of: process.processIdentifier))
        #expect(line.program == "/bin/sleep")
        #expect(line.arguments == ["30", "0"])
    }

    /// Runs copies of sleep under other names; only the one called llm counts,
    /// whatever the command line of the other says.
    @Test func otherProgramsWithLLMInTheirNameAreNotSessions() throws {
        let directory = try temporaryDirectory()
        let script = directory.appendingPathComponent("vllm")
        try "#!/bin/sh\nsleep 30\n".write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)

        let process = Process()
        process.executableURL = script
        process.arguments = ["serve"]
        try process.run()
        defer { process.terminate() }

        #expect(!Session.running().contains { $0.pid == process.processIdentifier })
    }
}
