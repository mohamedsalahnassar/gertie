@testable import Gertie
import AVFoundation
import SwiftUI
import XCTest

/// What is really on the screen, looked at sixty times a second. The film "steps" gets brighter by 3 with every picture, so each can be told by its colour.
@MainActor final class ViewTests: XCTestCase {
    var window: UIWindow!, view: GertieView!, eye: Eye!, heard: [String] = []

    /// Notes each new picture that the layer shows, and when it shows none
    @MainActor final class Eye: NSObject {
        let view: GertieView; var seen: [(frame: Int?, at: CFTimeInterval)] = [], link: CADisplayLink?, longest = 0.0, last = 0.0
        init(_ v: GertieView) { view = v; super.init(); link = CADisplayLink(target: self, selector: #selector(look)); link!.add(to: .main, forMode: .common) }
        @objc func look(_ l: CADisplayLink) {
            if last > 0 { longest = max(longest, l.timestamp - last) }; last = l.timestamp
            let f = now; if seen.isEmpty || seen.last!.frame != f { seen.append((f, CACurrentMediaTime())) }
        }
        var now: Int? {
            guard view.player.layer.opacity == 1 else { return -1 } // the poster
            guard #available(iOS 17.4, *), let b = (view.player.layer as! AVSampleBufferDisplayLayer).sampleBufferRenderer.displayedPixelBuffer() else { return nil }
            CVPixelBufferLockBaseAddress(b, .readOnly); defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
            let v = CVPixelBufferGetBaseAddress(b)!.assumingMemoryBound(to: UInt8.self)[6 * CVPixelBufferGetBytesPerRow(b) + 161]; return Int(((Double(v) - 40) / 3).rounded())
        }
        var frames: [Int?] { seen.map(\.frame) }
        func forget() { seen = [] }
    }

    func film(_ n: String) async throws -> GertieFilm { try await GertieFilm.open(Bundle.main.url(forResource: n, withExtension: "mp4", subdirectory: "Films")!) }
    func wait(_ s: Double) async throws { try await Task.sleep(nanoseconds: UInt64(s * 1e9)) }
    func put(_ f: GertieFilm?, _ timeline: String = "main") {
        let scene = UIApplication.shared.connectedScenes.first as! UIWindowScene
        window = UIWindow(windowScene: scene); window.rootViewController = UIViewController(); window.isHidden = false
        view = GertieView(frame: CGRect(x: 40, y: 120, width: 288, height: 144)); eye = Eye(view); heard = []
        view.onTimeline = { [unowned self] in heard.append("timeline " + $0) }; view.onCue = { [unowned self] in heard.append("cue " + $0) }; view.onEnd = { [unowned self] in heard.append("end " + $0) }; view.onError = { [unowned self] in heard.append("error \($0)") }
        view.show(f, timeline: timeline); window.rootViewController!.view.addSubview(view)
    }
    override func tearDown() async throws { eye?.link?.invalidate(); window?.isHidden = true; window = nil; view = nil; eye = nil }
    /// Frames may be missed by the eye, but not shown in a wrong order. Neighbours can look alike by one
    func follows(_ seen: [Int?], _ parts: [Range<Int>], _ why: String, file: StaticString = #filePath, line: UInt = #line) {
        var p = 0, last = -1, wrong: [String] = []
        for f in seen { guard let f, f >= 0 else { wrong.append(f == nil ? "nothing" : "poster"); continue }
            if parts[p].lowerBound - 1...parts[p].upperBound ~= f, f >= last - 1 { last = max(last, f) } else if p + 1 < parts.count, parts[p + 1].lowerBound - 1...parts[p + 1].upperBound ~= f { p += 1; last = f } else { wrong.append("\(f)") } }
        XCTAssertTrue(wrong.isEmpty && p == parts.count - 1, "\(why): \(wrong) in \(seen.map { $0.map(String.init) ?? "-" }.joined(separator: " "))", file: file, line: line)
    }

    func testShowsAllPicturesInOrder() async throws {
        put(try await film("steps")); try await wait(3.6)
        let seen = Array(eye.frames.drop { $0 == -1 }) // the opening stands there until the film is ready
        follows(seen, [0..<20, 20..<35, 20..<35, 35..<45, 45..<60], "main"); XCTAssertGreaterThan(Set(seen).count, 50); XCTAssertEqual(heard, ["timeline main", "cue land", "end main"])
        XCTAssertLessThan(eye.longest, 0.12, "the main thread was held up")
    }
    func testSwitchesAtTheEndOfTheClipAndAtOnce() async throws {
        put(try await film("steps")); try await wait(0.45); eye.forget(); view.play("other"); try await wait(1.2); follows(eye.frames, [0..<20, 45..<60, 35..<45], "in turn")
        put(try await film("steps")); try await wait(0.45); eye.forget(); let t = CACurrentMediaTime(); view.play("other", now: true); try await wait(0.5); follows(eye.frames, [0..<20, 45..<60], "at once")
        let late = eye.seen.first { ($0.frame ?? 0) >= 44 }!.at - t; print("GERTIE at once after", late); XCTAssertLessThan(late, 0.15)
    }
    func testKeepsItsPlaceOffTheWindow() async throws {
        put(try await film("good")); try await wait(0.4); view.removeFromSuperview(); try await wait(0.1); let there = eye.now!; try await wait(1.5); XCTAssertFalse(view.player.decoding); XCTAssertEqual(eye.now, there)
        eye.forget(); window.rootViewController!.view.addSubview(view); try await wait(1); follows(eye.frames, [0..<30, 30..<60], "put back"); XCTAssertEqual(Double(eye.frames[0]!), Double(there), accuracy: 2)
        eye.forget(); view.isActive = false; view.isActive = true; try await wait(0.3); follows(eye.frames, [30..<60], "off and on")
    }
    func testAnotherFilmLeavesNoGap() async throws {
        let a = try await film("good"), b = try await film("steps"); put(a); let t = CACurrentMediaTime(); while eye.now ?? 0 < 10, CACurrentMediaTime() - t < 5 { try await wait(0.01) }; eye.forget(); eye.look(eye.link!); view.film = b; try await wait(0.5); XCTAssertFalse(eye.frames.contains(nil) || eye.frames.contains(-1), "\(eye.frames)"); let old = eye.frames[0]!, new = eye.frames.compactMap { $0 }; XCTAssertGreaterThan(old, 5); let cut = try XCTUnwrap(new.firstIndex { $0 < old - 3 }); XCTAssertLessThanOrEqual(new[cut], 2, "\(new)"); XCTAssertLessThan(new[..<cut].max()!, old + 3)
        view.film = nil; try await wait(0.2); XCTAssertEqual(eye.now, -1); XCTAssertNil(view.layer.sublayers!.last!.contents)
    }
    func testAnotherFilmWithATimelineOfItsOwn() async throws {
        let a = try await film("good"), b = try await film("steps"); var poster: CALayer { view.layer.sublayers!.last! } // "other" of b begins with frame 45, and a is before frame 30
        /// The old picture stays, then comes the new film from its first right picture on
        func check(_ why: String, line: UInt = #line) {
            let s = eye.frames, cut = s.firstIndex { ($0 ?? 0) >= 44 } ?? s.count; XCTAssertFalse(s.contains(nil) || s.contains(-1), "\(why): \(s)", line: line); XCTAssertTrue(cut > 0 && cut < s.count && s[..<cut].allSatisfy { 5...29 ~= $0 ?? 0 } && s[cut...].allSatisfy { ($0 ?? 0) >= 44 }, "\(why): \(s)", line: line)
            if cut < s.count { print("GERTIE \(why): the new film after", eye.seen[cut].at - swapped) }
        }
        var swapped = 0.0; func start() async throws { put(a); let t = CACurrentMediaTime(); while eye.now ?? 0 < 10, CACurrentMediaTime() - t < 5 { try await wait(0.01) }; eye.forget(); eye.look(eye.link!); swapped = CACurrentMediaTime() }
        try await start(); view.show(b, timeline: "other"); try await wait(0.4); check("another film"); XCTAssertEqual(view.timeline, "other")
        try await start(); view.film = b; view.play("other", now: true); try await wait(0.4); check("play at once"); XCTAssertEqual(heard, ["timeline main", "timeline other"])
        try await start(); for _ in 0..<5 { view.show(b, timeline: "other"); view.film = a }; view.show(b, timeline: "other"); try await wait(0.4); check("quick changes")
        // nil in between means that the old one is not wanted any more
        try await start(); view.film = nil; XCTAssertEqual(eye.now, -1); view.show(b, timeline: "other"); let t = CACurrentMediaTime(); while poster.contents == nil, eye.now == -1, CACurrentMediaTime() - t < 1 { try await wait(0.002) }; print("GERTIE after nil: a picture after", CACurrentMediaTime() - t); try await wait(0.4); XCTAssertTrue(eye.frames.dropFirst().allSatisfy { $0 == -1 || ($0 ?? 0) >= 44 }, "\(eye.frames)"); XCTAssertGreaterThanOrEqual(eye.now!, 44)
        // the new one begins with a wait: its first picture stands there meanwhile, not the old one
        var d = b.strip.data; let x = Data(#""main":["a",{"play":"b","times":2}"#.utf8); d.replaceSubrange(d.range(of: x)!, with: Data(#""main":[{"hold":0.6},"a"          "#.utf8)); let waits = try await GertieFilm.open(d)
        try await start(); view.film = waits; try await wait(0.4); XCTAssertEqual(eye.now, -1); XCTAssertTrue(poster.contents as! CGImage === waits.opening); try await wait(0.5); XCTAssertFalse(eye.frames.contains(nil)); XCTAssertTrue(0...15 ~= eye.now!, "\(eye.frames)")
        // covered: nothing is decoded, and a picture of the new film takes the place of the old one
        try await start(); view.isActive = false; view.show(b, timeline: "other"); try await wait(0.4); XCTAssertFalse(view.player.decoding); XCTAssertFalse(eye.frames.contains(nil)); XCTAssertEqual(eye.now, -1); XCTAssertNotNil(poster.contents); eye.forget(); view.isActive = true; try await wait(0.3); XCTAssertFalse(eye.frames.contains(nil)); XCTAssertGreaterThanOrEqual(eye.now!, 44)
    }
    func testAnotherFilmWhileNothingMoves() async throws {
        GertieView.calm = true; defer { GertieView.calm = nil }; let a = try await film("good"), b = try await film("steps"); put(a); try await wait(0.2); let poster = view.layer.sublayers!.last!; XCTAssertTrue(poster.contents as! CGImage === a.poster)
        view.show(b, timeline: "other"); var seen: [CGImage] = []; for _ in 0..<150 { let i = try XCTUnwrap(poster.contents as! CGImage?); if seen.last !== i { seen.append(i) }; try await wait(0.002) }
        XCTAssertEqual(seen.count, 2); XCTAssertTrue(seen[0] === a.poster && seen[1] !== b.poster && seen[1] !== b.opening); XCTAssertEqual(eye.now, -1); XCTAssertFalse(view.player.decoding)
        // and when it has to stand still in the middle of playing
        GertieView.calm = false; put(a); try await wait(0.4); eye.forget(); view.show(b, timeline: "other"); try await wait(0.3); GertieView.calm = true; NotificationCenter.default.post(name: .NSProcessInfoPowerStateDidChange, object: nil); let p = view.layer.sublayers!.last!; for _ in 0..<100 { XCTAssertTrue(eye.now != -1 || p.contents != nil); try await wait(0.002) }; XCTAssertEqual(eye.now, -1); XCTAssertFalse(eye.frames.contains(nil))
    }
    func testShowDoesNothingWhenNothingChanged() async throws {
        let f = try await film("steps"); put(f); view.show(f); view.show(f); XCTAssertFalse(view.play("nothing")); try await wait(0.3); view.show(f, timeline: "nothing"); XCTAssertEqual(view.timeline, "main"); try await wait(0.2); XCTAssertEqual(heard, ["timeline main"])
        view.show(f, timeline: "other", now: true); view.show(f, timeline: "other"); try await wait(1.2); XCTAssertEqual(heard, ["timeline main", "timeline other", "cue land", "end other"]); XCTAssertEqual(eye.now!, 44, accuracy: 1)
        view.removeFromSuperview(); try await wait(0.2); window.rootViewController!.view.addSubview(view); try await wait(0.3); XCTAssertEqual(eye.now!, 44, accuracy: 1); XCTAssertEqual(heard.count, 4) // what has ended stays as it ended
        view.show(f, timeline: "other", replay: 1); try await wait(1.2); XCTAssertEqual(heard.count, 7)
    }
    func testAWaitBeforeTheFirstClip() async throws {
        var d = try Data(contentsOf: Bundle.main.url(forResource: "steps", withExtension: "mp4", subdirectory: "Films")!); let a = Data(#""main":["a",{"play":"b","times":2}"#.utf8), b = Data(#""main":[{"hold":0.6},"a"          "#.utf8); XCTAssertEqual(a.count, b.count); d.replaceSubrange(d.range(of: a)!, with: b)
        put(try await GertieFilm.open(d)); try await wait(0.4); XCTAssertEqual(eye.frames, [-1]); try await wait(0.6); XCTAssertFalse(eye.frames.contains(nil)); XCTAssertGreaterThan(eye.now!, 5)
    }
    func testManyQuickChanges() async throws {
        let films = [try await film("good"), try await film("steps"), try await film("plain"), try await film("loop-only")]; put(films[0])
        for i in 0..<300 { switch i % 5 { case 0: view.film = films[i / 5 % 4]; case 1: view.play("other", now: i % 2 == 0); case 2: view.play(); case 3: view.isActive.toggle(); default: view.film = i % 3 == 0 ? nil : films[1] }; if i % 7 == 0 { try await wait(0.01) } }
        view.isActive = true; view.film = nil; view.show(films[1], timeline: "other"); heard = []; eye.forget(); try await wait(1.4); XCTAssertEqual(heard, ["timeline other", "cue land", "end other"]); follows(Array(eye.frames.drop { $0.map { $0 < 44 } ?? true }), [45..<60, 35..<45], "after it all")
    }
    func testSwiftUIStartsWithItsTimeline() async throws {
        let f = try await film("steps"); var heard: [String] = []; let scene = UIApplication.shared.connectedScenes.first as! UIWindowScene; window = UIWindow(windowScene: scene)
        func page(_ t: String, _ n: Int = 0) -> some View { GertieFilmView(f, timeline: t, replay: n).onTimeline { heard.append($0) }.onEnd { heard.append("end " + $0) }.frame(width: 288, height: 144) }
        let host = UIHostingController(rootView: page("other")); window.rootViewController = host; window.isHidden = false; try await wait(1.3); XCTAssertEqual(heard, ["other", "end other"])
        host.rootView = page("other", 1); try await wait(1.2); XCTAssertEqual(heard, ["other", "end other", "other", "end other"])
    }
    func testStandsStillAndTellsAllTheSame() async throws {
        GertieView.calm = true; defer { GertieView.calm = nil }; let change = { DispatchQueue.global().async { NotificationCenter.default.post(name: .NSProcessInfoPowerStateDidChange, object: nil) } } // the system does not send it on the main thread
        put(try await film("steps")); try await wait(0.3); XCTAssertEqual(heard, ["timeline main", "cue land", "end main"]); let poster = view.layer.sublayers!.last!, first = poster.contents as! CGImage
        view.play("other"); try await wait(0.3); XCTAssertEqual(Array(heard.dropFirst(3)), ["timeline other", "cue land", "end other"]); XCTAssertFalse(poster.contents as! CGImage === first); XCTAssertEqual(eye.frames, [-1]); XCTAssertFalse(view.player.decoding)
        // allowed to move again: what has ended stays, and the next one moves
        GertieView.calm = false; change(); try await wait(0.3); XCTAssertEqual(eye.frames, [-1]); heard = []; view.play("other"); try await wait(0.4); XCTAssertTrue(view.player.decoding); XCTAssertEqual(heard, ["timeline other"])
        // and still in the middle of it, with another one asked for
        view.play("main"); GertieView.calm = true; change(); try await wait(0.3); XCTAssertEqual(heard, ["timeline other", "timeline main", "cue land", "end main"]); XCTAssertEqual(eye.now, -1); XCTAssertFalse(view.player.decoding)
    }
    func testAnswersToAnEndDoNotSpin() async throws {
        GertieView.calm = true; defer { GertieView.calm = nil }; let f = try await film("steps") // "other" lasts 0.83 s, "main" 3.3 s
        put(f, "other"); var ends = 0; view.onEnd = { [unowned self] _ in ends += 1; view.play("other") }; try await wait(0.5); XCTAssertEqual(ends, 1, "the first end comes at once"); try await wait(2); XCTAssertEqual(ends, 3, "one a second")
        view.onEnd = { [unowned self] _ in ends += 1; view.play("main") }; try await wait(0.8); XCTAssertEqual(ends, 4); try await wait(2.5); XCTAssertEqual(ends, 4, "as long as main would have taken"); try await wait(1.2); XCTAssertEqual(ends, 5)
        // from a cue, and what the app asks for by itself comes at once again
        view.onEnd = nil; var cues = 0; view.onCue = { [unowned self] _ in cues += 1; if cues < 9 { view.play("other") } }; try await wait(0.3); view.play("other"); try await wait(0.3); XCTAssertEqual(cues, 1); try await wait(1); XCTAssertEqual(cues, 2); view.onCue = nil
        view.play("main"); try await wait(0.2); view.onEnd = { _ in ends += 1 }; ends = 0; view.play("other"); try await wait(0.2); XCTAssertEqual(ends, 1)
    }
    func testAnswersThroughSwiftUIDoNotSpin() async throws {
        GertieView.calm = true; defer { GertieView.calm = nil }; final class Count: ObservableObject { @Published var n = 0 }
        struct Page: View { let film: GertieFilm; @ObservedObject var count: Count; var body: some View { GertieFilmView(film, timeline: "other", replay: count.n).onEnd { _ in count.n += 1 }.frame(width: 288, height: 144) } }
        let c = Count(); window = UIWindow(windowScene: UIApplication.shared.connectedScenes.first as! UIWindowScene); window.rootViewController = UIHostingController(rootView: Page(film: try await film("steps"), count: c)); window.isHidden = false
        try await wait(0.6); XCTAssertEqual(c.n, 1); try await wait(2); XCTAssertEqual(c.n, 3)
    }
    func testRestsWhenScrolledAway() async throws {
        let f = try await film("good"); func all(_ v: UIView) -> [GertieView] { v.subviews.flatMap { ($0 as? GertieView).map { [$0] } ?? all($0) } }; func scroller(_ v: UIView) -> UIScrollView? { (v as? UIScrollView) ?? v.subviews.lazy.compactMap { scroller($0) }.first }
        window = UIWindow(windowScene: UIApplication.shared.connectedScenes.first as! UIWindowScene)
        let host = UIHostingController(rootView: ScrollView { LazyVStack { ForEach(0..<40, id: \.self) { _ in GertieFilmView(f).frame(height: 150) } } }); window.rootViewController = host; window.isHidden = false; try await wait(0.6)
        let first = all(host.view); XCTAssertTrue(first[0].player.decoding); let s = scroller(host.view)!; for i in 1...6 { s.setContentOffset(CGPoint(x: 0, y: CGFloat(i) * 400), animated: true); try await wait(0.25) }; try await wait(1.6)
        let on = (Set(first + all(host.view))).filter(\.player.decoding); XCTAssertFalse(on.contains(first[0])); XCTAssertLessThanOrEqual(on.count, Int(window.bounds.height + 200) / 150 + 2); XCTAssertGreaterThan(on.count, 2)
        s.setContentOffset(.zero, animated: false); try await wait(0.8); XCTAssertTrue(all(host.view).contains { $0.player.decoding && $0.convert($0.bounds, to: nil).minY < 200 })
    }
    func testNothingStaysBehind() async throws {
        weak var gone: GertieView?; let f = try await film("good")
        do { let v = GertieView(frame: CGRect(x: 0, y: 0, width: 96, height: 48)); let w = UIWindow(windowScene: UIApplication.shared.connectedScenes.first as! UIWindowScene); w.isHidden = false; v.onCue = { _ in }; v.film = f; w.addSubview(v); try await wait(0.3); v.removeFromSuperview(); w.isHidden = true; gone = v }
        try await wait(0.4); XCTAssertNil(gone)
    }
}
