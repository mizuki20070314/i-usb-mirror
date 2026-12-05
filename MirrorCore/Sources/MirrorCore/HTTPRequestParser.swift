import Foundation

public struct HTTPRequest: Equatable, Sendable {
    public let method: String
    /// Path component without query string, e.g. "/stream.mjpg".
    public let path: String
    /// Full request target as sent, e.g. "/stream.mjpg?t=1".
    public let rawTarget: String
    public let version: String
    /// Header names stored lowercased.
    public let headers: [String: String]

    public init(method: String, path: String, rawTarget: String, version: String, headers: [String: String]) {
        self.method = method
        self.path = path
        self.rawTarget = rawTarget
        self.version = version
        self.headers = headers
    }

    public func header(_ name: String) -> String? {
        headers[name.lowercased()]
    }
}

public enum HTTPRequestParser {
    /// Parses a raw HTTP request (or just the header section). Returns nil if malformed.
    public static func parse(_ data: Data) -> HTTPRequest? {
        guard let string = String(data: data, encoding: .utf8) else { return nil }
        return parse(string)
    }

    /// Parses a raw HTTP request string. Returns nil if malformed.
    public static func parse(_ string: String) -> HTTPRequest? {
        // Accept both CRLF and LF.
        let normalized = string.replacingOccurrences(of: "\r\n", with: "\n")
        let headerEnd = normalized.range(of: "\n\n")
        let headerBlock: String
        if let headerEnd = headerEnd {
            headerBlock = String(normalized[..<headerEnd.lowerBound])
        } else {
            // May be an incomplete read; still try to parse the lines we have.
            headerBlock = normalized.trimmingCharacters(in: CharacterSet(charactersIn: "\n"))
        }

        let lines = headerBlock.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard let requestLine = lines.first, !requestLine.isEmpty else { return nil }

        let parts = requestLine.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3 else { return nil }

        let method = parts[0].trimmingCharacters(in: .whitespaces)
        let rawTarget = parts[1].trimmingCharacters(in: .whitespaces)
        let version = parts[2].trimmingCharacters(in: .whitespaces)

        guard !method.isEmpty, !rawTarget.isEmpty, version.hasPrefix("HTTP/") else { return nil }

        let path = rawTarget.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? rawTarget

        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            if line.isEmpty { continue }
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = String(line[..<colon]).trimmingCharacters(in: .whitespaces).lowercased()
            let value = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            if !name.isEmpty {
                headers[name] = value
            }
        }

        return HTTPRequest(method: method, path: path, rawTarget: rawTarget, version: version, headers: headers)
    }
}
