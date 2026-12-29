@preconcurrency import AVFoundation
import CryptoKit
import XCTest
@testable import Gertie

final class GertieTests: XCTestCase {
    private func file(_ n: String) -> URL { Bundle.module.url(forResource: n, withExtension: "mp4", subdirectory: "Films")! }
    private func open(_ n: String) async -> Result<GertieFilm, Error> { do { return .success(try await GertieFilm.open(file(n))) } catch { return .failure(error) } }

    func testReadsTheTag() async throws {
        let t = try await GertieTag.read(from: file("good"))
        XCTAssertEqual(t?.intro, 0..<30); XCTAssertEqual(t?.loop, 30..<60); XCTAssertEqual(t?.fps, 30); XCTAssertEqual(t?.ink, .dark)
        XCTAssertEqual(t?.color, CGRect(x: 0, y: 0, width: 96, height: 48)); XCTAssertEqual(t?.mask, CGRect(x: 0, y: 56, width: 96, height: 24))
        let plain = try await GertieTag.read(from: file("plain")); XCTAssertNil(plain)
    }

    func testRefusesWhatItCannotFollow() async {
        for (n, want) in [("newer", GertieError.newerTag(2)), ("no-frames", .badTag("frames that are not there")), ("no-pixels", .badTag("pixels that are not there")), ("garbage", .badTag("not readable")), ("cut-off", .unreadable)] {
            guard case .failure(let e) = await open(n) else { XCTFail(n + " was accepted"); continue }
            XCTAssertEqual(e as? GertieError, want, n)
        }
        for j in [#"{"gertie":1,"fps":30}"#, #"{"gertie":1,"fps":0,"loop":[0,9]}"#, #"{"gertie":1,"fps":30,"loop":[9,9]}"#, #"{"gertie":1,"fps":30,"loop":[0,9],"mask":[0,0,0,5]}"#, #"{"gertie":1,"fps":30,"loop":[0,9.5]}"#] { XCTAssertThrowsError(try GertieTag(json: j), j) }
    }

    func testPosterIsTheFirstPictureOfTheLoopAndHasTheMask() async throws {
        let f = try await GertieFilm.open(file("good")); XCTAssertEqual(f.poster.width, 96); XCTAssertEqual(f.poster.height, 48); XCTAssertEqual(f.ink, .dark)
        let top = pixel(f.poster, 40, 6), low = pixel(f.poster, 40, 42)
        XCTAssertEqual(top.a, 255); XCTAssertEqual(low.a, 0); XCTAssertEqual(Double(top.v), 40 + 3 * 30, accuracy: 6)
    }

    // every picture that comes out, in order, over the intro and two rounds
    func testPlaysTheIntroOnceAndThenTheLoop() async throws {
        let seen = try await pictures("good", 3), want = Array(0..<60) + Array(30..<60)
        XCTAssertEqual(seen.count, 90)
        for (i, p) in seen.enumerated() { XCTAssertEqual(Double(p.top.v), Double(40 + 3 * want[i]), accuracy: 7, "picture \(i)"); XCTAssertEqual(p.top.a, 255); XCTAssertEqual(p.low.a, 0) }
        let loop = try await pictures("loop-only", 3); XCTAssertEqual(Double(loop[60].top.v), 40, accuracy: 7); XCTAssertEqual(Double(loop[59].top.v), 40 + 3 * 59, accuracy: 7)
        let plain = try await pictures("plain", 3); XCTAssertEqual(Double(plain[60].top.v), 40, accuracy: 9)
        let intro = try await GertieFilm.open(file("intro-only")), (item, again) = try await GertiePlayer.item(intro); XCTAssertNil(again)
        let length = try await item.asset.load(.duration); XCTAssertEqual(length.seconds, 2, accuracy: 0.01)
    }

    func testCacheTakesOnlyTheAnnouncedFile() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), cache = GertieCache(folder: folder, keep: 1); defer { try? FileManager.default.removeItem(at: folder) }
        let sum = { (n: String) in SHA256.hash(data: try! Data(contentsOf: self.file(n))).map { String(format: "%02x", $0) }.joined() }
        let f = try await cache.film(from: file("good"), sha256: sum("good")); XCTAssertEqual(f.tag?.loop, 30..<60)
        do { _ = try await cache.film(from: file("plain"), sha256: String(repeating: "0", count: 64)); XCTFail("wrong checksum accepted") } catch { XCTAssertEqual(error as? GertieError, .wrongFile) }
        do { _ = try await cache.film(from: file("garbage"), sha256: sum("garbage")); XCTFail("bad film accepted") } catch { XCTAssertEqual(error as? GertieError, .badTag("not readable")) }
        let again = try await cache.film(sha256: sum("good")); XCTAssertEqual(again, f)
        do { _ = try await cache.film(sha256: "../../x"); XCTFail("a path is not a checksum") } catch { XCTAssertEqual(error as? GertieError, .wrongFile) }
    }

    private struct Seen { let top, low: (v: UInt8, a: UInt8) }
    private func pictures(_ n: String, _ seconds: Double) async throws -> [Seen] {
        let film = try await GertieFilm.open(file(n)), (item, _) = try await GertiePlayer.item(film), reader = try AVAssetReader(asset: item.asset), tracks = try await item.asset.loadTracks(withMediaType: .video)
        let how: [String: Any] = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA], out: AVAssetReaderOutput
        if let v = item.videoComposition { let o = AVAssetReaderVideoCompositionOutput(videoTracks: tracks, videoSettings: how); o.videoComposition = v; out = o } else { out = AVAssetReaderTrackOutput(track: tracks[0], outputSettings: how) }
        reader.add(out); reader.timeRange = CMTimeRange(start: .zero, duration: CMTime(seconds: seconds, preferredTimescale: 600)); reader.startReading()
        var seen: [Seen] = []
        while let s = out.copyNextSampleBuffer() { guard let b = CMSampleBufferGetImageBuffer(s) else { continue }
            CVPixelBufferLockBaseAddress(b, .readOnly); let p = CVPixelBufferGetBaseAddress(b)!.assumingMemoryBound(to: UInt8.self), r = CVPixelBufferGetBytesPerRow(b)
            seen.append(Seen(top: (p[6 * r + 161], p[6 * r + 163]), low: (p[42 * r + 161], p[42 * r + 163]))); CVPixelBufferUnlockBaseAddress(b, .readOnly) }
        return seen
    }
    private func pixel(_ i: CGImage, _ x: Int, _ y: Int) -> (v: UInt8, a: UInt8) {
        var px = [UInt8](repeating: 0, count: i.width * i.height * 4); let c = CGContext(data: &px, width: i.width, height: i.height, bitsPerComponent: 8, bytesPerRow: i.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.draw(i, in: CGRect(x: 0, y: 0, width: i.width, height: i.height)); let o = (y * i.width + x) * 4; return (px[o + 1], px[o + 3])
    }
}
