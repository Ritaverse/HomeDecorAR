import Foundation
import CryptoKit

enum ModelDownloader {
    static func cacheDirectory() throws -> URL {
        let base = try FileManager.default.url(for: .cachesDirectory,
                                               in: .userDomainMask, appropriateFor: nil, create: true)
        let dir = base.appendingPathComponent("Models", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Downloads a USDZ from `remote`, caching by URL hash. Returns the local file URL.
    static func download(_ remote: URL) async throws -> URL {
        let key = SHA256.hash(data: Data(remote.absoluteString.utf8))
            .map { String(format: "%02x", $0) }.joined()
        let dest = try cacheDirectory().appendingPathComponent("\(key).usdz")
        if FileManager.default.fileExists(atPath: dest.path) { return dest }

        let (tmp, response) = try await URLSession.shared.download(from: remote)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        try? FileManager.default.removeItem(at: dest)
        try FileManager.default.moveItem(at: tmp, to: dest)
        return dest
    }
}
