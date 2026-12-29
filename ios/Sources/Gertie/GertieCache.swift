import CryptoKit
import Foundation

/// Fetches films and keeps the last ones on the device. A file only gets in when its size and checksum are as announced and a picture came out of it.
public actor GertieCache {
    private let folder: URL, keep: Int, most: Int, session: URLSession

    /// keep: how many films stay on the device. most: the largest file taken, in bytes
    public init(folder: URL? = nil, keep: Int = 3, most: Int = 12_000_000, session: URLSession = .shared) {
        self.folder = folder ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("gertie", isDirectory: true)
        self.keep = keep; self.most = most; self.session = session
        try? FileManager.default.createDirectory(at: self.folder, withIntermediateDirectories: true)
    }

    /// sha256: the checksum in small letters. It should come from a place you trust, over https, because it decides which file is accepted
    public func film(from url: URL, sha256: String) async throws -> GertieFilm {
        if let f = try? await film(sha256: sha256) { return f }
        let (data, answer) = try await session.data(from: url)
        guard (answer as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? true, data.count <= most else { throw GertieError.wrongFile }
        guard SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == sha256 else { throw GertieError.wrongFile }
        let file = path(sha256); try data.write(to: file, options: .atomic)
        do { let f = try await GertieFilm.open(file); tidy(); return f } catch { try? FileManager.default.removeItem(at: file); throw error }
    }

    /// A film that was fetched before. Works without a connection
    public func film(sha256: String) async throws -> GertieFilm {
        guard sha256.count == 64, sha256.allSatisfy({ $0.isHexDigit }) else { throw GertieError.wrongFile }
        let file = path(sha256); guard FileManager.default.fileExists(atPath: file.path) else { throw GertieError.unreadable }
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path)
        return try await GertieFilm.open(file)
    }

    private func path(_ sha: String) -> URL { folder.appendingPathComponent(sha + ".mp4") }
    private func tidy() {
        let all = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        let when = { (u: URL) in (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast }
        for u in all.filter({ $0.pathExtension == "mp4" }).sorted(by: { when($0) > when($1) }).dropFirst(keep) { try? FileManager.default.removeItem(at: u) }
    }
}
