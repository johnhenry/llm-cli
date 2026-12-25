import Foundation
import Testing
@testable import llm

@Suite struct GenerateInputTests {
    @Test func aPipeIsReadWithOrWithoutAPrompt() {
        let pipe = Pipe()
        let descriptor = pipe.fileHandleForReading.fileDescriptor
        #expect(GenerateCommand.shouldReadInput(descriptor, hasPrompt: true))
        #expect(GenerateCommand.shouldReadInput(descriptor, hasPrompt: false))
    }

    @Test func aSocketIsOnlyReadWhenThereIsNoPrompt() {
        var sockets: [Int32] = [0, 0]
        #expect(socketpair(AF_UNIX, SOCK_STREAM, 0, &sockets) == 0)
        defer { sockets.forEach { close($0) } }
        #expect(!GenerateCommand.shouldReadInput(sockets[0], hasPrompt: true))
        #expect(GenerateCommand.shouldReadInput(sockets[0], hasPrompt: false))
    }
}
