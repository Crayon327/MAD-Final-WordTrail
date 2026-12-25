import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

private final class NoRedirect: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URL,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

struct PassageClient: Sendable {
    static let demo = "http://127.0.0.1:8734/reading.json"
    static func endpoint(_ address: String) -> URL? {
        guard let url = URL(string: address.trimmingCharacters(in: .whitespacesAndNewlines)),
              let host = url.host?.lowercased(), !host.isEmpty, url.user == nil, url.password == nil,
              url.query == nil, url.fragment == nil,
              url.scheme == "https" || (url.scheme == "http" && ["127.0.0.1", "localhost"].contains(host))
        else { return nil }
        return url
    }

    private static func validate(_ response: URLResponse, url: URL) throws {
        guard let http = response as? HTTPURLResponse,
              http.statusCode == 200, http.url == url, http.mimeType == "application/json"
        else { throw WordTrailError.unavailable }
        if http.expectedContentLength > 32_768 { throw WordTrailError.oversized }
    }

    func download(from address: String) async throws -> Passage {
        guard let url = Self.endpoint(address) else { throw WordTrailError.invalidAddress }
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 6
        config.timeoutIntervalForResource = 12
        config.httpShouldSetCookies = false
        config.urlCache = nil
        let session = URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        #if canImport(Darwin)
        let (stream, response) = try await session.bytes(for: request)
        try Self.validate(response, url: url)
        var buffer = Data()
        for try await byte in stream {
            guard buffer.count < 32_768 else { throw WordTrailError.oversized }
            buffer.append(byte)
        }
        let data = buffer
        #else
        let (data, response) = try await session.data(for: request)
        try Self.validate(response, url: url)
        #endif
        try Task.checkCancellation()
        return try await Task.detached(priority: .utility) { try Passage.decode(data) }.value
    }
}
