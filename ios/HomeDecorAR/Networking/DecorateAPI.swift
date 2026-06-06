import Foundation

/// Streaming client for the backend `/decorate` SSE endpoint.
actor DecorateAPI {
    static let shared = DecorateAPI()

    /// Override this in `Settings` or via `Info.plist` key `BackendBaseURL`.
    static var baseURL: URL {
        if let s = Bundle.main.object(forInfoDictionaryKey: "BackendBaseURL") as? String,
           let u = URL(string: s) { return u }
        return URL(string: "http://localhost:8787")!
    }

    /// Streams `DecorateEvent`s as the server emits them.
    func stream(request: DecorateRequest) -> AsyncThrowingStream<DecorateEvent, Error> {
        AsyncThrowingStream { continuation in
            Task {
                do {
                    var req = URLRequest(url: Self.baseURL.appendingPathComponent("decorate"))
                    req.httpMethod = "POST"
                    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    req.setValue("text/event-stream", forHTTPHeaderField: "Accept")
                    req.httpBody = try JSONEncoder().encode(request)

                    let (bytes, response) = try await URLSession.shared.bytes(for: req)
                    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                        throw URLError(.badServerResponse)
                    }
                    let decoder = JSONDecoder()
                    for try await line in bytes.lines {
                        guard line.hasPrefix("data:") else { continue }
                        let json = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                        guard let data = json.data(using: .utf8) else { continue }
                        let event = try decoder.decode(DecorateEvent.self, from: data)
                        continuation.yield(event)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }
}
