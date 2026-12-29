@preconcurrency import AVFoundation
import CryptoKit
import XCTest
@testable import Gertie

final class GertieTests: XCTestCase {
    private func file(_ n: String) -> URL { Bundle.module.url(forResource: n, withExtension: "mp4", subdirectory: "Films")! }
    private func open(_ n: String) async -> Result<GertieFilm, Error> { do { return .success(try await GertieFilm.open(file(n))) } catch { return .failure(error) } }

    func testReadsTheTag() throws {
        let t = try GertieTag.read(from: file("good"))
        XCTAssertEqual(t?.clips, ["intro": 0..<30, "loop": 30..<60]); XCTAssertEqual(t?.timelines, ["main": [.play("intro", times: .once, speed: 1), .play("loop", times: .forever, speed: 1)]]); XCTAssertEqual(t?.fps, 30); XCTAssertEqual(t?.ink, .dark)
        XCTAssertEqual(t?.color, CGRect(x: 0, y: 0, width: 96, height: 48)); XCTAssertEqual(t?.mask, CGRect(x: 0, y: 56, width: 96, height: 24))
        XCTAssertNil(try GertieTag.read(from: file("plain")))
        let s = try GertieTag.read(from: file("steps"))!; XCTAssertEqual(s.clips, ["a": 0..<20, "b": 20..<35, "c": 35..<45, "d": 45..<60]); XCTAssertEqual(s.cues, ["land": [37]]); XCTAssertEqual(s.stills, ["other": 50]); XCTAssertEqual(s.names, ["main", "other"])
    }

    // a film that is opened again is the same film, so that the view goes on with it. The order of a dictionary changes from one reading to the next
    func testReadsTheSameTagEachTime() throws {
        let lines = (1...9).map { #""t\#($0)":[{"pick":["a",{"pick":["b","a"]}]}]"# }.joined(separator: ","), json = #"{"gertie":2,"fps":30,"clips":{"a":[0,20],"b":[20,35]},"timelines":{"main":["a",{"pick":["a","b"]}],\#(lines)}}"#
        let first = try GertieTag(json: json); for _ in 0..<50 { XCTAssertEqual(try GertieTag(json: json), first) }
    }

    // the cases that all players share, written by tests/make-timelines.cjs
    private struct Cases: Decodable {
        struct Run: Decodable, Equatable { let timeline, clip: String, value: Double }
        struct Go: Decodable { let at: Int, to: String }
        struct Play: Decodable { let name, tag: String, random: [Double], go: [Go], runs: [Run] }
        struct Wrong: Decodable { let name, tag: String }
        struct Still: Decodable { let tag, timeline: String, frame: Int }
        struct Last: Decodable { let tag, timeline: String, seconds: Double }
        struct Comment: Decodable { let name, bytes, `is`: String, spaces: Int }
        let plays: [Play], wrong: [Wrong], stills: [Still], lasts: [Last], comments: [Comment]
    }
    func testFollowsTimelinesLikeTheOtherPlayers() throws {
        let all = try JSONDecoder().decode(Cases.self, from: Data(contentsOf: Bundle.module.url(forResource: "timelines", withExtension: "json", subdirectory: "Films")!)); XCTAssertGreaterThan(all.plays.count, 10)
        for p in all.plays {
            var i = 0, h = Playhead(try GertieTag(json: p.tag), "main") { defer { i += 1 }; return p.random[i % p.random.count] }
            for (k, want) in p.runs.enumerated() {
                for g in p.go where g.at == k { h.start(g.to) }; let r = h.next(), got: Cases.Run
                switch r?.run { case .clip(let c, let s): got = .init(timeline: r!.timeline, clip: c, value: s); case .hold(let s): got = .init(timeline: r!.timeline, clip: "hold", value: s == .infinity ? -1 : (s * 1e6).rounded() / 1e6); case nil: got = .init(timeline: "", clip: "end", value: 0) }
                XCTAssertEqual(got, want, "\(p.name), step \(k)")
            }
        }
        for w in all.wrong { XCTAssertThrowsError(try GertieTag(json: w.tag), w.name) }
        for s in all.stills { XCTAssertEqual(try GertieTag(json: s.tag).still(s.timeline), s.frame, s.tag) }
        for l in all.lasts { let t = try GertieTag(json: l.tag).lasts(l.timeline); XCTAssertEqual(t == .infinity ? -1 : t, l.seconds, accuracy: 1e-9, l.tag) }; XCTAssertGreaterThan(all.lasts.count, 5); XCTAssertGreaterThan(all.comments.count, 10)
        for c in all.comments { let d = Data(base64Encoded: c.bytes)! + Data(repeating: 32, count: c.spaces), got: String; do { got = try Strip.tag(d) == nil ? "plain" : "tag" } catch { got = "error" }; XCTAssertEqual(got, c.is, c.name) }
        // half of a pair, and nothing but brackets: a reader must not stop the app
        XCTAssertEqual(JSON(#"["\ud83d\ude00","\ud83dx","\ude00"]"#), .list([.text("\u{1F600}"), .text("\u{FFFD}x"), .text("\u{FFFD}")])); XCTAssertNil(JSON(String(repeating: "[", count: 65_000))); XCTAssertEqual(JSON("1e999"), .number(.infinity))
    }

    func testRefusesWhatItCannotFollow() async {
        for (n, want) in [("newer", GertieError.newerTag(3)), ("no-frames", .badTag("frames that are not there")), ("no-pixels", .badTag("pixels that are not there")), ("garbage", .badTag("not readable")), ("cut-off", .unreadable), ("no-key", .badTag("clip a is cut where there is no key frame"))] {
            guard case .failure(let e) = await open(n) else { XCTFail(n + " was accepted"); continue }
            XCTAssertEqual(e as? GertieError, want, n)
        }
        for j in [#"{"gertie":1,"fps":30,"loop":[9,9]}"#, #"{"gertie":1,"fps":30,"loop":[0,9.5]}"#, #"{"gertie":true,"fps":30,"loop":[0,9]}"#, "[]", ""] { XCTAssertThrowsError(try GertieTag(json: j), j) }
    }

    func testDamagedFilesNeverCrash() throws {
        let good = try Data(contentsOf: file("steps")); var seed: UInt64 = 7; func chance() -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int(seed >> 33) }
        let moov = good.range(of: Data("moov".utf8))!.lowerBound
        for _ in 0..<4000 { var d = good; for _ in 0...(chance() % 3) { d[moov + chance() % 1800] = UInt8(chance() & 255) }; if let s = try? Strip(d) { for f in s.samples { _ = s.bytes(f) }; if let t = try? s.tag() { try? t.check(s) } } }
        // whole numbers and names wrong, not only single bytes
        let boxes = ["mdhd", "stsd", "stsz", "stsc", "stts", "ctts", "stss", "stco", "avcC", "mdia", "stbl", "ilst"].map { good.range(of: Data($0.utf8))!.lowerBound }
        for i in 0..<4000 { var d = good; for _ in 0...(chance() % 3) { let b = boxes[chance() % boxes.count], at = b - 4 + 4 * (chance() % 8); d.replaceSubrange(at..<at + 4, with: [[0, 0, 0, 0], [0, 0, 0, 8], [0x7F, 0xFF, 0xFF, 0xFF], [0xFF, 0xFF, 0xFF, 0xFF], [0, 0, 0, 1]][chance() % 5] as [UInt8]) }; if i % 2 == 0 { let c = boxes[7]; d.replaceSubrange(c..<c + 4, with: Data("co64".utf8)) }; if let s = try? Strip(d) { for f in s.samples { _ = s.bytes(f) } } }
        for n in stride(from: 0, to: good.count, by: max(1, good.count / 200)) { _ = try? Strip(good.prefix(n)) }
    }

    func testStillsHaveTheMask() async throws {
        let f = try await GertieFilm.open(file("good")); XCTAssertEqual(f.poster.width, 96); XCTAssertEqual(f.poster.height, 48); XCTAssertEqual(f.ink, .dark)
        let top = pixel(f.poster, 40, 6), low = pixel(f.poster, 40, 42)
        XCTAssertEqual(top.a, 255); XCTAssertEqual(low.a, 0); XCTAssertEqual(Double(top.v), 40 + 3 * 30, accuracy: 6)
        let s = try await GertieFilm.open(file("steps")), i = try await s.still(of: "other"); XCTAssertEqual(s.timelines, ["main", "other"]); XCTAssertEqual(Double(pixel(i, 40, 6).v), 40 + 3 * 50, accuracy: 6)
    }

    // every picture that comes out, in order, with its time
    func testShowsEveryPictureInItsPlace() async throws {
        for (n, want) in [("good", Array(0..<60) + Array(30..<60) + Array(30..<60)), ("loop-only", Array(0..<60) + Array(0..<30)), ("plain", Array(0..<60) + Array(0..<30))] {
            let seen = try await pictures(n, want.count); XCTAssertEqual(seen.count, want.count)
            for (i, p) in seen.enumerated() { XCTAssertEqual(p.v, Double(40 + 3 * want[i]), accuracy: 9, "\(n), picture \(i)"); XCTAssertEqual(p.at, Double(i) / 30, accuracy: 1e-6) }
        }
        let intro = try await pictures("intro-only", 100); XCTAssertEqual(intro.count, 60)
        // main: a, then b twice, c at half speed, a wait of half a second, then d
        let a = Array(0..<20), b = Array(20..<35), c = Array(35..<45), d = Array(45..<60), seen = try await pictures("steps", 200), want = a + b + b + c + d
        XCTAssertEqual(seen.count, want.count); for (i, p) in seen.enumerated() where i < want.count { XCTAssertEqual(p.v, Double(40 + 3 * want[i]), accuracy: 9, "steps, picture \(i)"); XCTAssertEqual(p.a, 255); XCTAssertEqual(p.low, 0) }
        XCTAssertEqual(seen[50].at, 50.0 / 30, accuracy: 1e-6); XCTAssertEqual(seen[51].at, 52.0 / 30, accuracy: 1e-6); XCTAssertEqual(seen[60].at, 70.0 / 30 + 0.5, accuracy: 1e-6)
    }

    func testGoesToAnotherTimeline() async throws {
        let f = try await GertieFilm.open(file("steps")); func value(_ r: Reel) throws -> Int? { try r.next().map { Int(((pixel($0.picture).v - 40) / 3).rounded()) } }
        // asked while a is playing and only a was laid out: b never begins. "other" is d, c
        var r = try Reel(f.strip, f.plan); for _ in 0..<5 { _ = try r.next() }; XCTAssertNil(r.go("other", now: 0.1, atOnce: false))
        var rest: [Int?] = []; for _ in 0..<18 { rest.append(try value(r)) }; XCTAssertEqual(rest.map { $0! }.enumerated().filter { abs($1 - ($0 < 15 ? $0 + 5 : $0 + 30)) > 1 }.count, 0, "\(rest)")
        // asked when three pictures of b were handed out already: they are taken back
        r = try Reel(f.strip, f.plan); for _ in 0..<23 { _ = try r.next() }; XCTAssertEqual(r.go("other", now: 0.6, atOnce: false)!, 20.0 / 30, accuracy: 1e-9)
        var n = try r.next()!; XCTAssertEqual(n.at, 20.0 / 30, accuracy: 1e-9); XCTAssertEqual(pixel(n.picture).v, 40 + 3 * 45, accuracy: 9)
        // at once
        r = try Reel(f.strip, f.plan); for _ in 0..<12 { _ = try r.next() }; XCTAssertEqual(r.go("other", now: 0.2, atOnce: true)!, 0.2, accuracy: 1e-9); n = try r.next()!; XCTAssertEqual(n.at, 0.2, accuracy: 1e-9); XCTAssertEqual(pixel(n.picture).v, 40 + 3 * 45, accuracy: 9)
        // after the end
        r = try Reel(f.strip, f.plan); while try r.next() != nil {}; XCTAssertTrue(r.over); _ = r.due(100); XCTAssertNil(r.go("other", now: 9, atOnce: false)); XCTAssertEqual(try r.next()!.at, 9, accuracy: 1e-9)
        // the decoder was taken away in the middle of a clip
        r = try Reel(f.strip, f.plan); for _ in 0..<27 { _ = try r.next() }; r.rest(); XCTAssertEqual(pixel(try r.next()!.picture).v, 40 + 3 * 27, accuracy: 9)
    }

    @MainActor func testTellsWhatHappensInTime() async throws {
        let f = try await GertieFilm.open(file("steps")), p = GertiePlayer(); var heard: [(String, Double)] = []; let t0 = Date(); func note(_ s: String) { heard.append((s, Date().timeIntervalSince(t0))) }
        p.onReady = { note("ready") }; p.onTimeline = { note("timeline " + $0) }; p.onCue = { note("cue " + $0) }; p.onEnd = { note("end " + $0) }; p.onError = { XCTFail("\($0)") }
        p.load(f); p.resume(); XCTAssertFalse(p.play("nothing"))
        try await Task.sleep(nanoseconds: 3_800_000_000); XCTAssertEqual(heard.map(\.0), ["timeline main", "ready", "cue land", "end main"])
        XCTAssertEqual(heard[2].1, 54.0 / 30, accuracy: 0.15); XCTAssertEqual(heard[3].1, 75.0 / 30 + 0.5 + 10.0 / 30, accuracy: 0.2) // times on this machine, with the start of the decoder in them
        heard = []; XCTAssertTrue(p.play("other")); try await Task.sleep(nanoseconds: 1_300_000_000); XCTAssertEqual(heard.map(\.0), ["timeline other", "cue land", "end other"]); p.stop()
    }

    // two minutes by chance: what comes out must be what the timeline says, picture by picture
    func testKeepsItsOrderThroughChanceWaitsAndSpeeds() async throws {
        let strip = try await GertieFilm.open(file("steps")).strip
        let tag = try GertieTag(json: #"{"gertie":2,"fps":30,"color":[0,0,96,48],"mask":[0,56,96,24],"clips":{"a":[0,20],"b":[20,35],"c":[35,45],"d":[45,60]},"timelines":{"main":["a",{"go":"rest"}],"rest":[{"repeat":[{"play":"b","times":[1,3]},{"pick":["c",{"play":"d","speed":2},{"repeat":["d","c"],"times":2}]},{"hold":[0,0.4]}]}]}}"#)
        func chance() -> () -> Double { var x: UInt64 = 99; return { x = x &* 6364136223846793005 &+ 1442695040888963407; return Double(x >> 11) / Double(1 << 53) } }
        let r = try Reel(strip, tag, random: chance()); var h = Playhead(tag, random: chance()), at = 0.0, n = 0, wrong: [String] = []
        while at < 120, let next = h.next() {
            guard case .clip(let c, let speed) = next.run else { if case .hold(let s) = next.run { at += s }; continue }
            for (k, i) in tag.clips[c]!.enumerated() {
                if n % 97 == 50 { r.rest() } // the decoder is lost now and then
                let p = try XCTUnwrap(try r.next()), due = at + Double(k) / 30 / speed
                if abs(p.at - due) > 1e-6 || abs(pixel(p.picture).v - Double(40 + 3 * i)) > 9 { wrong.append("\(n): \(c) \(k)") }; n += 1; _ = r.due(p.at)
            }
            at += Double(tag.clips[c]!.count) / 30 / speed
        }
        XCTAssertEqual(wrong, []); XCTAssertGreaterThan(n, 2500); XCTAssertLessThan(r.runs.count, 10)
    }

    func testWaitsForEverWithoutHangingOrGrowing() async throws {
        let strip = try await GertieFilm.open(file("steps")).strip
        func reel(_ main: String) throws -> Reel { try Reel(strip, try GertieTag(json: #"{"gertie":2,"fps":30,"clips":{"a":[0,20]},"timelines":{"main":\#(main)}}"#)) }
        for wait in ["1", "0.000001", "[0,0.000001]"] {
            let r = try reel(#"["a",{"repeat":[{"hold":\#(wait)}]}]"#); var n = 0; while let p = try r.next(before: 1) { XCTAssertLessThan(p.at, 1); n += 1; XCTAssertEqual(CVPixelBufferGetPixelFormatType(p.picture), kCVPixelFormatType_32BGRA) } // a film without a mask gets its colours like the others
            XCTAssertEqual(n, 20); XCTAssertFalse(r.over); for _ in 0..<50 { XCTAssertNil(try r.next(before: 1.2)) }; XCTAssertLessThan(r.runs.count, 4)
        }
        let r = try reel(#"["a",{"hold":3},"a"]"#); while try r.next(before: 1) != nil {}; XCTAssertEqual(r.end, 20.0 / 30 + 3, accuracy: 1e-9); XCTAssertEqual(try r.next(before: 4)!.at, r.laid - 1.0 / 30, accuracy: 1e-9)
    }

    /// "steps" with other words in place of the first two steps of its timeline "main"
    private func steps(_ words: String) throws -> Data {
        var d = try Data(contentsOf: file("steps")); let a = Data(#""main":["a",{"play":"b","times":2},{"play":"c","speed":0.5},{"hold":0.5},"d"]"#.utf8), b = Data((#""main":"# + words).utf8); XCTAssertLessThanOrEqual(b.count, a.count); let r = try XCTUnwrap(d.range(of: a)); d.replaceSubrange(r, with: b + Data(repeating: 32, count: a.count - b.count)); return d
    }
    @MainActor func testAWaitWithoutEndNeverEndsAndGivesTheDecoderBack() async throws {
        let f = try await GertieFilm.open(try steps(#"["a",{"repeat":[{"hold":0}]},"b"]"#)), p = GertiePlayer(); var heard: [String] = []; p.onClip = { heard.append($0) }; p.onEnd = { heard.append("end " + $0) }; p.onError = { XCTFail("\($0)") }; p.load(f); p.resume()
        try await Task.sleep(nanoseconds: 2_600_000_000); XCTAssertEqual(heard, ["a"]); XCTAssertFalse(p.decoding); XCTAssertEqual(p.readings.pictures, 20)
        p.play("other"); try await until { heard.contains("end other") }; XCTAssertEqual(heard, ["a", "d", "c", "end other"]); p.stop()
    }
    @MainActor func testHoldsFewPicturesAlsoWhenAFilmRunsFast() async throws {
        var d = try steps(#"[{"repeat":[{"play":"a","speed":4}]}]"#); d.replaceSubrange(d.range(of: Data(#""fps":30"#.utf8))!, with: Data(#""fps":60"#.utf8)) // 240 pictures a second
        let p = GertiePlayer(); var clips = 0; p.onClip = { _ in clips += 1 }; p.onError = { XCTFail("\($0)") }; p.load(try await GertieFilm.open(d)); try await until { p.waiting == 12 }; XCTAssertEqual(p.waiting, 12)
        p.resume(); var most = 0; for _ in 0..<40 { try await Task.sleep(nanoseconds: 20_000_000); most = max(most, p.waiting) }; XCTAssertLessThanOrEqual(most, 12); XCTAssertGreaterThan(p.readings.pictures, 100); XCTAssertGreaterThan(clips, 4)
        // at the usual speed nothing is different: 0.2 s
        p.pause(); p.load(try await GertieFilm.open(file("good"))); try await until { p.waiting > 4 }; XCTAssertTrue(5...6 ~= p.waiting, "\(p.waiting)"); p.stop()
    }
    @MainActor func testSaysThatItIsReadyWhilePaused() async throws {
        let f = try await GertieFilm.open(file("steps")), p = GertiePlayer(); var heard: [String] = []; p.onReady = { heard.append("ready") }; p.onTimeline = { heard.append($0) }; p.onEnd = { heard.append("end " + $0) }
        p.load(f, timeline: "other"); try await until { !heard.isEmpty }; try await Task.sleep(nanoseconds: 200_000_000); XCTAssertEqual(heard, ["ready"]); p.resume(); try await until { heard.contains("end other") }; XCTAssertEqual(heard, ["ready", "other", "end other"])
        heard = []; p.onReady = { [weak p] in heard.append("ready"); p?.resume() }; p.pause(); p.load(f, timeline: "other"); try await until { heard.contains("end other") }; XCTAssertEqual(heard, ["ready", "other", "end other"]); p.stop()
    }

    @MainActor func testAnotherTimelineBeforeTheFirstPicture() async throws {
        let f = try await GertieFilm.open(file("steps"))
        for now in [true, false] {
            let p = GertiePlayer(); var heard: [String] = []; p.onReady = { heard.append("ready") }; p.onTimeline = { heard.append($0) }; p.onEnd = { heard.append("end " + $0) }; p.load(f); p.play("other", now: now); p.resume()
            try await until { heard.contains("end other") }; XCTAssertTrue(heard.contains("ready"), "\(heard)"); XCTAssertEqual(heard.filter { $0 != "ready" }, now ? ["other", "end other"] : ["main", "other", "end other"]); p.stop()
        }
        let p = GertiePlayer(); var first: String?; p.onTimeline = { first = first ?? $0 }; p.load(f, timeline: "other"); p.resume(); try await Task.sleep(nanoseconds: 300_000_000); XCTAssertEqual(first, "other"); p.stop()
    }

    @MainActor func testGivesTheDecoderBack() async throws {
        let f = try await GertieFilm.open(file("good")), p = GertiePlayer(); var clips: [String] = []; p.onClip = { clips.append($0) }; p.load(f); p.resume()
        try await Task.sleep(nanoseconds: 400_000_000); XCTAssertTrue(p.decoding)
        p.pause(); try await Task.sleep(nanoseconds: 1_600_000_000); XCTAssertFalse(p.decoding); let t = p.seconds, before = clips.count, began = Date(); XCTAssertEqual(clips.first, "intro")
        p.resume(); try await until { clips.count > before }; XCTAssertTrue(p.decoding); XCTAssertEqual(clips.last, "loop"); XCTAssertLessThanOrEqual(p.seconds, t + Date().timeIntervalSince(began) + 0.05); XCTAssertEqual(p.readings.clips, clips.count); XCTAssertNotNil(p.readings.start)
        // also when a film has ended and its last picture stays
        p.load(try await GertieFilm.open(file("steps")), timeline: "other"); try await Task.sleep(nanoseconds: 2_600_000_000); XCTAssertFalse(p.decoding)
        p.stop()
    }

    @MainActor func testNothingStaysBehind() async throws {
        let f = try await GertieFilm.open(file("steps")); weak var player: GertiePlayer?, layer: CALayer?
        do { let p = GertiePlayer(); p.onEnd = { _ in }; p.load(f); p.resume(); p.play("other"); player = p; layer = p.layer; try await Task.sleep(nanoseconds: 300_000_000) }
        try await Task.sleep(nanoseconds: 300_000_000); XCTAssertNil(player); XCTAssertNil(layer)
    }

    // known colours in, known colours out, and nothing runs over from the mask or the space between
    func testColoursAreThoseOfTheFilm() throws {
        let tag = try GertieTag(json: #"{"gertie":1,"fps":30,"loop":[0,1],"color":[0,0,32,16],"mask":[0,16,32,16]}"#), painter = try Painter(tag, width: 32, height: 32)
        for (rgb, alpha) in [((255, 0, 0), 255), ((0, 255, 0), 255), ((30, 90, 200), 255), ((255, 255, 255), 128), ((250, 180, 40), 64), ((255, 255, 255), 0)] as [((Double, Double, Double), Double)] {
            let y = 0.2126 * rgb.0 + 0.7152 * rgb.1 + 0.0722 * rgb.2, cb = (rgb.2 - y) / 1.8556, cr = (rgb.0 - y) / 1.5748; func code(_ v: Double) -> UInt8 { UInt8((v * 219 / 255 + 16).rounded()) }
            var made: CVPixelBuffer?; CVPixelBufferCreate(nil, 32, 32, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, [kCVPixelBufferMetalCompatibilityKey: true, kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary, &made); let b = made!
            CVPixelBufferLockBaseAddress(b, []); for plane in 0...1 { let p = CVPixelBufferGetBaseAddressOfPlane(b, plane)!.assumingMemoryBound(to: UInt8.self), r = CVPixelBufferGetBytesPerRowOfPlane(b, plane)
                for v in 0..<(plane == 0 ? 32 : 16) { for u in 0..<32 { p[v * r + u] = plane == 0 ? (v < 16 ? code(y) : code(alpha)) : v < 8 ? UInt8((128 + (u % 2 == 0 ? cb : cr) * 224 / 255).rounded()) : 128 } } }; CVPixelBufferUnlockBaseAddress(b, [])
            let o = try painter.paint(b); CVPixelBufferLockBaseAddress(o, .readOnly); defer { CVPixelBufferUnlockBaseAddress(o, .readOnly) }
            let p = CVPixelBufferGetBaseAddress(o)!.assumingMemoryBound(to: UInt8.self), r = CVPixelBufferGetBytesPerRow(o); var worst = 0.0
            for v in 0..<16 { for u in 0..<32 { let q = v * r + u * 4, a = alpha / 255; for (k, want) in [rgb.2 * a, rgb.1 * a, rgb.0 * a, alpha].enumerated() { worst = max(worst, abs(Double(p[q + k]) - want)) } } }
            XCTAssertLessThanOrEqual(worst, 3, "\(rgb), \(alpha)")
        }
    }

    /// The film "plain", whose upper part is bright and whose lower part is black, with another matrix in its track: turned clockwise by so much
    private func turned(_ degrees: Int) throws -> Data {
        var d = try Data(contentsOf: file("plain")); let at = d.range(of: Data("tkhd".utf8))!.lowerBound + 4 + 40, one: Int32 = 65536
        for (i, v) in [90: [0, one, -one, 0], 180: [-one, 0, 0, -one], 270: [0, -one, one, 0]][degrees]!.enumerated() { d.replaceSubrange(at + [0, 4, 12, 16][i]..<at + [0, 4, 12, 16][i] + 4, with: withUnsafeBytes(of: v.bigEndian) { Data($0) }) }
        return d
    }
    func testVideosOfPhonesStandUpright() async throws {
        for (degrees, size, bright, dark) in [(90, CGSize(width: 80, height: 96), (60, 48), (4, 48)), (180, CGSize(width: 96, height: 80), (48, 60), (48, 4)), (270, CGSize(width: 80, height: 96), (20, 48), (76, 48))] {
            let f = try await GertieFilm.open(try turned(degrees)); XCTAssertNil(f.url); XCTAssertEqual(f.size, size); XCTAssertEqual(f.strip.turned, degrees)
            let i = try await f.still(of: "main"); for p in [f.poster, i] { XCTAssertEqual(Double(pixel(p, bright.0, bright.1).v), 40, accuracy: 9, "\(degrees)"); XCTAssertEqual(pixel(p, dark.0, dark.1).v, 0) }
            // and while it plays
            let r = try Reel(f.strip, f.plan, plain: true); for n in 0..<70 { let b = try r.next()!.picture; guard n % 23 == 0 else { continue }
                CVPixelBufferLockBaseAddress(b, .readOnly); defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }; let p = CVPixelBufferGetBaseAddress(b)!.assumingMemoryBound(to: UInt8.self), row = CVPixelBufferGetBytesPerRow(b)
                XCTAssertEqual([CVPixelBufferGetWidth(b), CVPixelBufferGetHeight(b)], [Int(size.width), Int(size.height)]); XCTAssertEqual(Double(p[bright.1 * row + bright.0 * 4 + 1]), Double(40 + 3 * (n % 60)), accuracy: 9); XCTAssertEqual(p[dark.1 * row + dark.0 * 4 + 1], 0) }
        }
        let straight = try await GertieFilm.open(file("plain")); XCTAssertEqual(straight.strip.turned, 0); XCTAssertEqual(straight.size, CGSize(width: 96, height: 80))
    }

    // a decoder leaves out what it cannot read, often without a word
    @MainActor func testSaysSoWhenPicturesAreDamaged() async throws {
        var d = try Data(contentsOf: file("steps")); let s = try Strip(d); for f in s.samples[22..<45] { for i in f.at..<f.at + f.size { d[i] = 0 } }
        let f = try await GertieFilm.open(d), p = GertiePlayer(); var heard: [String] = []; p.onError = { heard.append("\($0)") }; p.onEnd = { _ in heard.append("end") }; p.load(f); p.resume(); try await Task.sleep(nanoseconds: 2_600_000_000); XCTAssertEqual(heard, ["unreadable"]); p.stop()
    }

    func testErrorsCanBeRead() async throws {
        for (e, words) in [(GertieError.unreadable, "H.264"), (.badTag("fps"), "wrong: fps."), (.newerTag(3), "version 3"), (.noTimeline("done"), "\"done\""), (.wrongFile, "checksum")] { let s = (e as Error).localizedDescription; XCTAssertTrue(s.contains(words) && s.hasSuffix("."), s) }
    }
    func testFirstPictureAndUnknownNames() async throws {
        let f = try await GertieFilm.open(file("good")); XCTAssertEqual(f.plan.opening(), 0); XCTAssertEqual(f.plan.still(), 30); XCTAssertEqual(Double(pixel(f.opening, 40, 6).v), 40, accuracy: 6); XCTAssertEqual(Double(pixel(f.poster, 40, 6).v), 130, accuracy: 6)
        do { _ = try await f.still(of: "nothing"); XCTFail("there is no such timeline") } catch { XCTAssertEqual(error as? GertieError, .noTimeline("nothing")) }
    }

    func testCacheTakesOnlyTheAnnouncedFile() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), cache = GertieCache(folder: folder, keep: 1); defer { try? FileManager.default.removeItem(at: folder) }
        let sum = { (n: String) in SHA256.hash(data: try! Data(contentsOf: self.file(n))).map { String(format: "%02x", $0) }.joined() }
        let f = try await cache.film(from: file("good"), sha256: sum("good")); XCTAssertEqual(f.tag?.clips["loop"], 30..<60)
        do { _ = try await cache.film(from: file("plain"), sha256: String(repeating: "0", count: 64)); XCTFail("wrong checksum accepted") } catch { XCTAssertEqual(error as? GertieError, .wrongFile) }
        do { _ = try await cache.film(from: file("garbage"), sha256: sum("garbage")); XCTFail("bad film accepted") } catch { XCTAssertEqual(error as? GertieError, .badTag("not readable")) }
        let again = try await cache.film(sha256: sum("good")); XCTAssertEqual(again, f)
        do { _ = try await cache.film(sha256: "../../x"); XCTFail("a path is not a checksum") } catch { XCTAssertEqual(error as? GertieError, .wrongFile) }
    }

    /// A server that would send 60 MB, a piece at a time
    private final class Flood: URLProtocol {
        static let lock = NSLock(); static var sent = 0, says = false, code = 200; private var on = true
        override class func canInit(with r: URLRequest) -> Bool { true }
        override class func canonicalRequest(for r: URLRequest) -> URLRequest { r }
        override func startLoading() {
            let all = 60_000_000; client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: Self.code, httpVersion: nil, headerFields: Self.says ? ["Content-Length": "\(all)"] : [:])!, cacheStoragePolicy: .notAllowed)
            Thread.detachNewThread { [self] in for _ in 0..<all / 100_000 { guard Self.lock.withLock({ on }) else { return }; client?.urlProtocol(self, didLoad: Data(count: 100_000)); Self.lock.withLock { Self.sent += 100_000 }; usleep(2000) }; client?.urlProtocolDidFinishLoading(self) }
        }
        override func stopLoading() { Self.lock.withLock { on = false } }
    }
    func testCacheStopsWhatIsTooLarge() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), c = URLSessionConfiguration.ephemeral; c.protocolClasses = [Flood.self]; defer { try? FileManager.default.removeItem(at: folder) }
        let cache = GertieCache(folder: folder, most: 1_000_000, session: URLSession(configuration: c)), sum = String(repeating: "0", count: 64)
        for (says, code, most) in [(true, 200, 2_000_000), (false, 200, 10_000_000), (false, 404, 2_000_000)] {
            Flood.lock.withLock { Flood.sent = 0; Flood.says = says; Flood.code = code }
            do { _ = try await cache.film(from: URL(string: "https://example.org/a.mp4")!, sha256: sum); XCTFail("too large, and taken") } catch { XCTAssertEqual(error as? GertieError, .wrongFile) }
            try await Task.sleep(nanoseconds: 100_000_000); let sent = Flood.lock.withLock { Flood.sent }; XCTAssertLessThan(sent, most, "announced: \(says)"); try await Task.sleep(nanoseconds: 50_000_000); XCTAssertEqual(Flood.lock.withLock { Flood.sent }, sent, "it goes on loading")
        }
        // given up by the app, also before it began
        Flood.lock.withLock { Flood.sent = 0; Flood.code = 200 }; let slow = GertieCache(folder: folder, session: URLSession(configuration: c))
        for wait in [0, 60_000_000] as [UInt64] { let t = Task { try await slow.film(from: URL(string: "https://example.org/a.mp4")!, sha256: sum) }; if wait > 0 { try await Task.sleep(nanoseconds: wait) }; t.cancel(); do { _ = try await t.value; XCTFail("given up, and there") } catch { XCTAssertNil(error as? GertieError) } }
    }

    /// Not a fixed time: the machine that runs the tests may be busy
    @MainActor private func until(_ done: () -> Bool) async throws { for _ in 0..<800 where !done() { try await Task.sleep(nanoseconds: 10_000_000) } }
    private struct Seen { let at, v, a, low: Double }
    private func pictures(_ n: String, _ most: Int) async throws -> [Seen] {
        let f = try await GertieFilm.open(file(n)), r = try Reel(f.strip, f.plan, plain: f.tag == nil); var seen: [Seen] = []
        while seen.count < most, let p = try r.next() { let q = pixel(p.picture); seen.append(Seen(at: p.at, v: q.v, a: q.a, low: q.low)) }
        return seen
    }
    private func pixel(_ b: CVPixelBuffer) -> (v: Double, a: Double, low: Double) {
        CVPixelBufferLockBaseAddress(b, .readOnly); defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
        if CVPixelBufferGetPixelFormatType(b) != kCVPixelFormatType_32BGRA { let r = CVPixelBufferGetBytesPerRowOfPlane(b, 0), y = CVPixelBufferGetBaseAddressOfPlane(b, 0)!.assumingMemoryBound(to: UInt8.self)[6 * r + 40]; return ((Double(y) - 16) * 255 / 219, 255, 0) }
        let p = CVPixelBufferGetBaseAddress(b)!.assumingMemoryBound(to: UInt8.self), r = CVPixelBufferGetBytesPerRow(b); return (Double(p[6 * r + 161]), Double(p[6 * r + 163]), Double(p[42 * r + 163]))
    }
    private func pixel(_ i: CGImage, _ x: Int, _ y: Int) -> (v: UInt8, a: UInt8) {
        var px = [UInt8](repeating: 0, count: i.width * i.height * 4); let c = CGContext(data: &px, width: i.width, height: i.height, bitsPerComponent: 8, bytesPerRow: i.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.draw(i, in: CGRect(x: 0, y: 0, width: i.width, height: i.height)); let o = (y * i.width + x) * 4; return (px[o + 1], px[o + 3])
    }
}
