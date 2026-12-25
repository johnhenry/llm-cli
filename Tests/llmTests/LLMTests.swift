import Testing
@testable import llm

@Suite struct LLMTests {
    @Test(arguments: [
        ["Hel", "Hello", "Hello", "Hello world"],
        ["👨", "👨\u{200D}👩", "👨\u{200D}👩 hi"],
        ["cafe", "cafe\u{301}", "cafe\u{301}s"],
        ["a\r", "a\r\n", "a\r\nb"],
    ])
    func deltasAddUpToTheWholeText(snapshots: [String]) {
        var previous = ""
        var joined = ""
        for snapshot in snapshots {
            joined += newText(in: snapshot, after: previous)
            previous = snapshot
        }
        #expect(Array(joined.unicodeScalars) == Array(snapshots.last!.unicodeScalars))
    }
}
