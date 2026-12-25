import Foundation

/// The little HTTP that `llm serve` needs: find the body of one request.
enum HTTPRequest: Equatable {
    /// More bytes are needed
    case incomplete
    case body(String)
    case invalid(statusCode: Int, reason: String)

    static let maximumSize = 10 * 1024 * 1024

    /// Looks at everything received so far on a connection.
    static func parse(_ data: Data) -> HTTPRequest {
        guard let headerEnd = data.range(of: Data("\r\n\r\n".utf8)) else {
            return data.count > maximumSize
                ? .invalid(statusCode: 413, reason: "Request too large")
                : .incomplete
        }

        let head = String(decoding: data[data.startIndex..<headerEnd.lowerBound], as: UTF8.self)
        var contentLength = 0

        for line in head.components(separatedBy: "\r\n").dropFirst() {
            let parts = line.split(separator: ":", maxSplits: 1)
            guard parts.count == 2 else { continue }
            let value = parts[1].trimmingCharacters(in: .whitespaces)

            switch parts[0].lowercased() {
            case "content-length":
                guard let length = Int(value), length >= 0 else {
                    return .invalid(statusCode: 400, reason: "Invalid Content-Length")
                }
                contentLength = length
            case "transfer-encoding":
                return .invalid(statusCode: 411, reason: "Content-Length required")
            default:
                break
            }
        }

        guard contentLength <= maximumSize else {
            return .invalid(statusCode: 413, reason: "Request too large")
        }

        let received = data[headerEnd.upperBound...]
        guard received.count >= contentLength else {
            return .incomplete
        }
        guard let body = String(data: received.prefix(contentLength), encoding: .utf8) else {
            return .invalid(statusCode: 400, reason: "Request body is not valid UTF-8")
        }
        return .body(body.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
