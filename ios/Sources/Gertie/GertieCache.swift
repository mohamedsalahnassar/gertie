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
        let data = try await Fetch(most).data(session.dataTask(with: url))
        guard SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == sha256 else { throw GertieError.wrongFile }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) // the system may have cleared it
        let file = path(sha256); try data.write(to: file, options: .atomic)
        do { let f = try await GertieFilm.open(file); tidy(); return f } catch { try? FileManager.default.removeItem(at: file); throw error }
    }

    /// A film that was fetched before. Works without a connection
    public func film(sha256: String) async throws -> GertieFilm {
        guard sha256.count == 64, sha256.allSatisfy({ "0123456789abcdef".contains($0) }) else { throw GertieError.wrongFile }
        let file = path(sha256); guard FileManager.default.fileExists(atPath: file.path) else { throw GertieError.unreadable }
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path)
        return try await GertieFilm.open(file)
    }

    /// One download that stops as soon as it is too large: by the length that is announced, and by what really comes
    private final class Fetch: NSObject, URLSessionDataDelegate, @unchecked Sendable {
        private let most: Int, lock = NSLock(); private var data = Data(), tooLarge = false, done: CheckedContinuation<Data, Error>?, result: Result<Data, Error>?
        init(_ most: Int) { self.most = most }
        func data(_ task: URLSessionDataTask) async throws -> Data {
            task.delegate = self // before anything else: a task may be cancelled before it began, and says so only once
            return try await withTaskCancellationHandler { try await withCheckedThrowingContinuation { c in if let r = lock.withLock({ if result == nil { done = c }; return result }) { c.resume(with: r) } else { task.resume() } } } onCancel: { task.cancel() }
        }
        private func refuse() { lock.withLock { tooLarge = true; data = Data() } }
        func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive r: URLResponse, completionHandler go: @escaping (URLSession.ResponseDisposition) -> Void) {
            let ok = (r as? HTTPURLResponse).map { (200..<300).contains($0.statusCode) } ?? true; if ok, r.expectedContentLength <= Int64(most) { go(.allow) } else { refuse(); go(.cancel) }
        }
        func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive d: Data) { if lock.withLock({ if !tooLarge { data.append(d) }; return data.count > most }) { refuse(); dataTask.cancel() } }
        func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, willCacheResponse r: CachedURLResponse, completionHandler keep: @escaping (CachedURLResponse?) -> Void) { keep(nil) } // this cache is enough
        func urlSession(_ s: URLSession, task: URLSessionTask, didCompleteWithError e: Error?) {
            let r: Result<Data, Error> = lock.withLock { let r: Result<Data, Error> = tooLarge ? .failure(GertieError.wrongFile) : e.map { .failure($0) } ?? .success(data); result = r; return r }
            lock.withLock { defer { done = nil }; return done }?.resume(with: r)
        }
    }

    private func path(_ sha: String) -> URL { folder.appendingPathComponent(sha + ".mp4") }
    private func tidy() {
        let all = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        let when = { (u: URL) in (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast }
        for u in all.filter({ $0.pathExtension == "mp4" }).sorted(by: { when($0) > when($1) }).dropFirst(keep) { try? FileManager.default.removeItem(at: u) }
    }
}
