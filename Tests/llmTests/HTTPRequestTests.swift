import Foundation
import Testing
@testable import llm

@Suite struct HTTPRequestTests {
    func request(_ headers: String, _ body: String = "") -> Data {
        Data("POST / HTTP/1.1\r\nHost: x\r\n\(headers)\r\n\r\n\(body)".utf8)
    }

    @Test func waitsForHeadersAndTheWholeBody() {
        #expect(HTTPRequest.parse(Data("POST / HTTP/1.1\r\nHo".utf8)) == .incomplete)
        #expect(HTTPRequest.parse(request("Content-Length: 9")) == .incomplete)
        #expect(HTTPRequest.parse(request("Content-Length: 9", "Say h")) == .incomplete)
        #expect(HTTPRequest.parse(request("Content-Length: 9", "Say hello")) == .body("Say hello"))
    }

    @Test func headerNamesIgnoreCaseAndBodyLinesAreKept() {
        #expect(HTTPRequest.parse(request("content-length: 8", "a\r\n\r\nb\r\n")) == .body("a\r\n\r\nb"))
    }

    @Test func aSplitMultibyteCharacterIsNotAnError() {
        let whole = request("Content-Length: 4", "🧠")
        #expect(HTTPRequest.parse(whole.dropLast(2)) == .incomplete)
        #expect(HTTPRequest.parse(whole) == .body("🧠"))
    }

    @Test func noBodyIsAnEmptyPrompt() {
        #expect(HTTPRequest.parse(Data("GET / HTTP/1.1\r\nHost: x\r\n\r\n".utf8)) == .body(""))
    }

    @Test func badRequestsGetAReason() {
        #expect(HTTPRequest.parse(request("Content-Length: 2") + Data([0xff, 0xfe]))
            == .invalid(statusCode: 400, reason: "Request body is not valid UTF-8"))
        #expect(HTTPRequest.parse(request("Content-Length: -1"))
            == .invalid(statusCode: 400, reason: "Invalid Content-Length"))
        #expect(HTTPRequest.parse(request("Content-Length: 99999999"))
            == .invalid(statusCode: 413, reason: "Request too large"))
        #expect(HTTPRequest.parse(request("Transfer-Encoding: chunked"))
            == .invalid(statusCode: 411, reason: "Content-Length required"))
    }
}
