import CoreGraphics
import Foundation

/// What a film says about itself: named clips on a strip of frames, and timelines that say in which order they play.
/// It is one line of JSON in the "comment" of the mp4, described in skills/gertie/references/format.md:
///
///     {"gertie":2,"fps":30,"clips":{"hello":[0,60],"idle":[60,180]},"timelines":{"main":["hello",{"play":"idle","times":"forever"}]}}
public struct GertieTag: Equatable, Sendable {
    public enum Ink: String, Sendable { case light, dark }
    public let fps: Int
    /// Names for parts of the strip. The end of a range is not part of it
    public let clips: [String: Range<Int>]
    /// The names of what can be played. There is always one called "main", which starts by itself
    public var names: [String] { timelines.keys.sorted() }
    let timelines: [String: [GertieStep]]
    /// Moments the app is told about: `onCue` is called when one of these frames is shown
    public let cues: [String: [Int]]
    /// Frames that stand for a timeline when nothing should move, where the file names them
    let stills: [String: Int]
    /// Where the colours are in the picture, in pixels. nil: all of it
    public let color: CGRect?
    /// Where the mask is, white for solid. nil: the film has no transparency
    public let mask: CGRect?
    /// The colour of text that can be read on the film. nil: the file does not say
    public let ink: Ink?

    /// Reads the tag of a file. Returns nil for a plain video without one.
    /// Throws if there is a tag that this version cannot follow, so that the app can keep what it was showing.
    public static func read(from url: URL) throws -> GertieTag? { try Strip(url).tag() }
}

/// One step of a timeline. Not public: another kind of step would then break every app that looks at them
indirect enum GertieStep: Equatable, Sendable {
    case play(String, times: Times, speed: Double)
    case `repeat`([GertieStep], times: Times)
    /// One of these, by chance, and not the same twice in a row
    case pick([GertieStep], id: Int)
    /// The last picture stays for so many seconds
    case hold(ClosedRange<Double>)
    /// A repeat without end in which nothing but waiting happens: one wait without end
    case wait
    /// On to another timeline
    case go(String)

    /// Only waiting, whatever chance decides
    var waits: Bool { switch self { case .wait, .hold: return true; case .repeat(let l, _), .pick(let l, _): return l.allSatisfy(\.waits); case .play, .go: return false } }

    /// Between `from` and `to` times, by chance. `forever` is Int.max for both
    struct Times: Equatable, Sendable { let from, to: Int; static let once = Times(from: 1, to: 1), forever = Times(from: .max, to: .max); var endless: Bool { from == .max } }
}

public enum GertieError: Error, Equatable, Sendable {
    /// The file cannot be played, or no picture comes out of it
    case unreadable
    /// The tag is damaged, or names frames or pixels that are not there
    case badTag(String)
    /// Made for a newer version of this library
    case newerTag(Int)
    /// The film has no timeline of this name
    case noTimeline(String)
    /// The download has another size or checksum than announced
    case wrongFile
}

/// For logs and messages to developers. People who use the app are better served with what stood there before
extension GertieError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .unreadable: return "The film cannot be played. The file is missing or damaged, or it is no H.264 or HEVC mp4."
        case .badTag(let why): return "The tag of the film is wrong: \(why). \"gertie info\" says more about the file."
        case .newerTag(let v): return "The film was made for version \(v) of the format, and this library knows versions 1 and 2. Update the library."
        case .noTimeline(let n): return "The film has no timeline called \"\(n)\". GertieFilm.timelines lists those it has."
        case .wrongFile: return "The download was refused. The server did not send the file, or the file is too large or has another checksum than announced."
        }
    }
}

extension GertieTag {
    init(json: String) throws {
        func bad(_ m: String) -> GertieError { .badTag(m) }
        guard json.utf8.count <= 65_536, case .map(let o)? = JSON(json) else { throw bad("not readable") }
        func whole(_ v: JSON?, _ what: String, _ range: ClosedRange<Double> = 0...1e8) throws -> Int { guard case .number(let d)? = v, d == d.rounded(), range.contains(d) else { throw bad(what) }; return Int(d) }
        func span(_ v: JSON?, _ what: String) throws -> Range<Int> { guard case .list(let a)? = v, a.count == 2 else { throw bad(what) }; let f = try whole(a[0], what), t = try whole(a[1], what); guard f < t else { throw bad(what) }; return f..<t }
        /// A field that may be left out. null is the same
        func given(_ k: String) -> JSON? { o[k] == .null ? nil : o[k] }
        func rect(_ what: String) throws -> CGRect? {
            guard let v = given(what) else { return nil }; guard case .list(let a) = v, a.count == 4 else { throw bad(what) }
            let n = try a.enumerated().map { try whole($1, what, ($0 > 1 ? 1 : 0)...8192) }; return CGRect(x: n[0], y: n[1], width: n[2], height: n[3])
        }
        /// Letters of the alphabet, digits, - and _, a letter first, 64 at most
        func isName(_ s: String) -> Bool { let u = Array(s.utf8), letter = { (c: UInt8) in (65...90).contains(c) || (97...122).contains(c) }; return (1...64).contains(u.count) && letter(u[0]) && u.allSatisfy { letter($0) || (48...57).contains($0) || $0 == 45 || $0 == 95 } }
        func names(_ k: String) throws -> [String: JSON]? {
            guard let v = given(k) else { return nil }; guard case .map(let m) = v else { throw bad(k) }
            if let n = m.keys.first(where: { !isName($0) }) { throw bad("the name \"\(n.prefix(80))\" in \(k)") }; return m
        }
        let version = try whole(o["gertie"], "gertie"); guard version == 1 || version == 2 else { throw GertieError.newerTag(version) }
        fps = try whole(o["fps"], "fps", 1...120); color = try rect("color"); mask = try rect("mask"); if case .text(let i)? = o["ink"] { ink = Ink(rawValue: i) } else { ink = nil }
        if let mask { guard let color else { throw bad("a mask without color") }; guard !mask.intersects(color) else { throw bad("mask and color overlap") } }

        if version == 1 { // an intro that plays once, and a loop
            var c: [String: Range<Int>] = [:]; for k in ["intro", "loop"] { if let v = given(k) { c[k] = try span(v, k) } }
            guard !c.isEmpty else { throw bad("neither intro nor loop") }
            clips = c; cues = [:]; stills = [:]; timelines = ["main": (c["intro"] == nil ? [] : [.play("intro", times: .once, speed: 1)]) + (c["loop"] == nil ? [] : [.play("loop", times: .forever, speed: 1)])]; return
        }

        guard let rawClips = try names("clips"), (1...256).contains(rawClips.count) else { throw bad("clips") }
        let clips = try rawClips.reduce(into: [String: Range<Int>]()) { $0[$1.key] = try span($1.value, "clip " + $1.key) }; self.clips = clips
        guard let raw = try names("timelines"), raw["main"] != nil else { throw bad("no timeline called main") }
        guard raw.count <= 64 else { throw bad("timelines") }

        var n = 0, id = 0
        func pair(_ v: JSON) -> [JSON] { if case .list(let a) = v { return a }; return [v, v] }
        func times(_ v: JSON?, _ or: GertieStep.Times, _ what: String) throws -> GertieStep.Times {
            guard let v else { return or }; if v == .text("forever") { return .forever }
            let a = pair(v); guard a.count == 2 else { throw bad(what) }; let f = try whole(a[0], what, 1...1e6), t = try whole(a[1], what, 1...1e6); guard f <= t else { throw bad(what) }
            return .init(from: f, to: t)
        }
        func list(_ v: JSON, _ whose: String, _ deep: Int) throws -> [GertieStep] {
            guard case .list(let a) = v, !a.isEmpty else { throw bad(whose + " is empty") }; guard deep <= 8 else { throw bad(whose + " is nested too deeply") }
            return try a.map { try step($0, whose, deep) }
        }
        func step(_ v: JSON, _ whose: String, _ deep: Int) throws -> GertieStep {
            n += 1; guard n <= 2000 else { throw bad("too many steps") }
            let s: [String: JSON]; switch v { case .text: s = ["play": v]; case .map(let m): s = m; default: throw bad("a step of " + whose) }
            let kinds = ["play", "repeat", "pick", "hold", "go"].filter { s[$0] != nil }; guard kinds.count == 1, let kind = kinds.first, let what = s[kind] else { throw bad("a step of " + whose) }
            for (k, on) in [("times", ["play", "repeat"]), ("speed", ["play"])] { if let v = s[k], v == .null || !on.contains(kind) { throw bad("\(k) in \(whose)") } }
            switch kind {
            case "play":
                guard case .text(let c) = what, isName(c), clips[c] != nil else { throw bad(whose + " plays an unknown clip") }
                var speed = 1.0; if let v = s["speed"] { guard case .number(let d) = v, (0.1...4).contains(d) else { throw bad("speed in " + whose) }; speed = d }
                return .play(c, times: try times(s["times"], .once, "times in " + whose), speed: speed)
            case "repeat": let l = try list(what, whose, deep + 1), t = try times(s["times"], .forever, "times in " + whose); return t.endless && l.allSatisfy(\.waits) ? .wait : .repeat(l, times: t)
            case "pick": let all = try list(what, whose, deep + 1); id += 1; return .pick(all, id: id)
            case "hold": let a = pair(what); guard a.count == 2, case .number(let f) = a[0], case .number(let t) = a[1], f >= 0, f <= t, t <= 3600 else { throw bad("hold in " + whose) }; return .hold(f...t)
            default: guard case .text(let g) = what, isName(g), raw[g] != nil else { throw bad(whose + " goes to an unknown timeline") }; return .go(g)
            }
        }
        timelines = try raw.sorted { $0.key < $1.key }.reduce(into: [:]) { $0[$1.key] = try list($1.value, $1.key, 1) }

        let rawCues = try names("cues") ?? [:]; guard rawCues.count <= 256 else { throw bad("cues") }
        cues = try rawCues.reduce(into: [:]) { let k = $1.key, a: [JSON]; if case .list(let l) = $1.value { a = l } else { a = [$1.value] }; guard (1...256).contains(a.count) else { throw bad("cue " + k) }; $0[k] = try a.map { try whole($0, "cue " + k) } }
        stills = try (try names("stills") ?? [:]).reduce(into: [:]) { guard raw[$1.key] != nil else { throw bad("a still for an unknown timeline") }; $0[$1.key] = try whole($1.value, "still " + $1.key) }
    }

    /// The tag may only name frames and pixels that are there, and clips begin at a key frame and end before one, or at the end
    func check(_ strip: Strip) throws {
        for (k, c) in clips.sorted(by: { $0.key < $1.key }) {
            guard c.upperBound <= strip.frames else { throw GertieError.badTag("frames that are not there") }
            guard strip.group(at: c.lowerBound) != nil, c.upperBound == strip.frames || strip.group(at: c.upperBound) != nil else { throw GertieError.badTag("clip \(k) is cut where there is no key frame") }
        }
        guard (cues.values.flatMap { $0 } + stills.values).allSatisfy({ $0 < strip.frames }) else { throw GertieError.badTag("frames that are not there") }
        for r in [color, mask].compactMap({ $0 }) where Int(r.maxX) > strip.across || Int(r.maxY) > strip.down { throw GertieError.badTag("pixels that are not there") }
    }

    /// The earliest frame of the clips. It stands where nothing else does
    private var least: Int { clips.values.map(\.lowerBound).min()! }

    /// The frame that stands for a timeline when nothing should move: what the file says, or the beginning of its first endless loop, or its last frame. Where it waits without end, the picture that stands there
    func still(_ timeline: String = "main") -> Int {
        var seen = Set<String>(), last: Int?
        func first(_ l: [GertieStep]) -> Int? { for s in l { switch s { case .play(let c, _, _): return clips[c]!.lowerBound; case .repeat(let m, _), .pick(let m, _): if let r = first(m) { return r }; case .wait: return last ?? least; case .hold, .go: break } }; return nil }
        func walk(_ name: String) -> Int? {
            guard seen.insert(name).inserted, let l = timelines[name] else { return nil }
            return stills[name] ?? inside(l)
        }
        func inside(_ l: [GertieStep]) -> Int? {
            for s in l {
                switch s {
                case .play(let c, let t, _): if t.endless { return clips[c]!.lowerBound }; last = clips[c]!.upperBound - 1
                case .repeat(let m, let t): if t.endless, let r = first(m) { return r }; if let r = inside(m) { return r }
                case .pick(let m, _): if let r = inside([m[0]]) { return r }
                case .wait: return last ?? least
                case .go(let n): return walk(n)
                case .hold: break
                }
            }
            return nil
        }
        return walk(timeline) ?? last ?? least
    }

    /// The first picture of a timeline. Where chance decides, that of the first choice
    func opening(_ timeline: String = "main") -> Int {
        var seen = Set<String>()
        func walk(_ l: [GertieStep]) -> Int? {
            for s in l { switch s { case .play(let c, _, _): return clips[c]!.lowerBound; case .repeat(let m, _), .pick(let m, _): if let r = walk(m) { return r }; case .wait: return least; case .go(let n): return seen.insert(n).inserted ? walk(timelines[n]!) : nil; case .hold: break } }
            return nil
        }
        return walk(timelines[timeline] ?? []) ?? least
    }

    /// The cues a timeline comes past, each once, in order. For when nothing moves but the app still waits for them. Where chance decides, the first choice counts
    func cuesOnTheWay(_ timeline: String) -> [String] {
        var seen: Set = [timeline], out: [String] = []
        func walk(_ l: [GertieStep]) -> Bool { // false: nothing comes after it
            for s in l {
                switch s {
                case .play(let c, let t, _): for (k, _) in cues.flatMap({ k, v in v.filter(clips[c]!.contains).map { (k, $0) } }).sorted(by: { ($0.1, $0.0) < ($1.1, $1.0) }) where !out.contains(k) { out.append(k) }; if t.endless { return false }
                case .repeat(let m, let t): if !walk(m) || t.endless { return false }
                case .pick(let m, _): if !walk([m[0]]) { return false }
                case .go(let n): if seen.insert(n).inserted { _ = walk(timelines[n]!) }; return false
                case .wait: return false
                case .hold: break
                }
            }
            return true
        }
        _ = walk(timelines[timeline] ?? []); return out
    }

    /// How long a timeline takes at least, in seconds: the lower end of every range, and the first of every choice. Infinite when it does not end by itself
    func lasts(_ timeline: String) -> Double {
        var seen: Set = [timeline], over = false
        func walk(_ l: [GertieStep]) -> Double {
            var sum = 0.0
            for s in l where !over {
                switch s {
                case .play(let c, let t, let speed): if t.endless { over = true; return .infinity }; sum += Double(clips[c]!.count) / (Double(fps) * speed) * Double(t.from)
                case .repeat(let m, let t): let one = walk(m); if over { return sum + one }; if t.endless { over = true; return .infinity }; sum += one * Double(t.from)
                case .pick(let m, _): sum += walk([m[0]])
                case .hold(let r): sum += r.lowerBound
                case .wait: over = true; return .infinity
                case .go(let n): sum += seen.insert(n).inserted ? walk(timelines[n]!) : .infinity; over = true
                }
            }
            return sum
        }
        return walk(timelines[timeline] ?? [])
    }
}

/// Just enough JSON for one line of tag, and as strict as the standard. The reader of the system lets commas at the end pass and takes the first of two equal keys, the other players the last
indirect enum JSON: Equatable {
    case null, bool(Bool), number(Double), text(String), list([JSON]), map([String: JSON])

    /// nil: that is not JSON, or it is nested deeper than 24
    init?(_ s: String) {
        let u = Array(s.utf8), end = u.count; var i = 0
        struct Wrong: Error {}
        func c(_ x: Character) -> UInt8 { x.asciiValue! }
        func now() throws -> UInt8 { guard i < end else { throw Wrong() }; return u[i] }
        func space() { while i < end, u[i] == 32 || u[i] == 9 || u[i] == 10 || u[i] == 13 { i += 1 } }
        func next(_ x: Character) throws -> Bool { space(); if try now() == c(x) { i += 1; return true }; return false }
        func must(_ x: Character) throws { guard try next(x) else { throw Wrong() } }
        func word(_ w: String, _ v: JSON) throws -> JSON { guard u[i...].starts(with: w.utf8) else { throw Wrong() }; i += w.utf8.count; return v }
        func digits() throws { guard (48...57).contains(try now()) else { throw Wrong() }; while i < end, (48...57).contains(u[i]) { i += 1 } }
        func number() throws -> JSON {
            let a = i; if u[i] == c("-") { i += 1 }; if try now() == c("0") { i += 1 } else { try digits() }
            if i < end, u[i] == c(".") { i += 1; try digits() }; if i < end, u[i] == c("e") || u[i] == c("E") { i += 1; if [c("+"), c("-")].contains(try now()) { i += 1 }; try digits() }
            return .number(Double(String(decoding: u[a..<i], as: UTF8.self)) ?? .infinity)
        }
        func code() throws -> UInt32 { var v: UInt32 = 0; for _ in 0..<4 { let x = try now(); i += 1; switch x { case 48...57: v = v << 4 | UInt32(x - 48); case 65...70: v = v << 4 | UInt32(x - 55); case 97...102: v = v << 4 | UInt32(x - 87); default: throw Wrong() } }; return v }
        func text() throws -> String {
            try must("\""); var out: [UInt8] = []
            while true {
                let x = try now(); i += 1; if x == c("\"") { return String(decoding: out, as: UTF8.self) }; guard x >= 32 else { throw Wrong() }; guard x == c("\\") else { out.append(x); continue }
                let e = try now(); i += 1
                switch Character(UnicodeScalar(e)) {
                case "\"", "\\", "/": out.append(e); case "n": out.append(10); case "t": out.append(9); case "r": out.append(13); case "b": out.append(8); case "f": out.append(12)
                case "u":
                    var v = try code(); if 0xD800..<0xDC00 ~= v, i + 1 < end, u[i] == c("\\"), u[i + 1] == c("u") { let back = i; i += 2; let low = try code(); if 0xDC00..<0xE000 ~= low { v = 0x10000 + (v - 0xD800) << 10 + (low - 0xDC00) } else { i = back } }
                    out += Array(String(UnicodeScalar(v).map(Character.init) ?? "\u{FFFD}").utf8) // half of a pair stands for nothing
                default: throw Wrong()
                }
            }
        }
        func value(_ deep: Int) throws -> JSON {
            guard deep <= 24 else { throw Wrong() }; space()
            switch Character(UnicodeScalar(try now())) {
            case "{":
                i += 1; var m: [String: JSON] = [:]; if try next("}") { return .map(m) }
                // Swift takes some signs for the same that are not, such as K and the sign for kelvin. No name and no field has such signs, so these keys are kept apart
                repeat { let k = try text(); try must(":"); m[k.utf8.allSatisfy { $0 < 128 } ? k : "?" + k] = try value(deep + 1) } while try next(","); try must("}"); return .map(m)
            case "[": i += 1; var l: [JSON] = []; if try next("]") { return .list(l) }; repeat { l.append(try value(deep + 1)) } while try next(","); try must("]"); return .list(l)
            case "\"": return .text(try text())
            case "t": return try word("true", .bool(true)); case "f": return try word("false", .bool(false)); case "n": return try word("null", .null)
            default: return try number()
            }
        }
        guard let v = try? value(0) else { return nil }; space(); guard i == end else { return nil }; self = v
    }
}

/// Follows a timeline, one clip after another. The players on Android and in the browser do the same, and ios/Tests/GertieTests/Films/timelines.json holds all of them to it.
struct Playhead {
    /// A hold may be infinite
    enum Run: Equatable { case clip(String, speed: Double), hold(Double) }
    private struct Level { let steps: [GertieStep]; var i = 0, left = 1, play = false }
    let tag: GertieTag; let random: () -> Double
    private(set) var timeline: String
    private var stack: [Level] = [], last: [Int: Int] = [:], fresh = true

    init(_ tag: GertieTag, _ timeline: String = "main", random: @escaping () -> Double = { .random(in: 0..<1) }) { self.tag = tag; self.random = random; self.timeline = timeline; start(timeline) }
    mutating func start(_ name: String) { timeline = name; fresh = true; stack = [Level(steps: tag.timelines[name] ?? [])] }

    /// What comes next, with the name of its timeline and whether that has just begun. nil at the end
    mutating func next() -> (run: Run, timeline: String, first: Bool)? {
        func count(_ t: GertieStep.Times) -> Int { t.from == t.to ? t.from : t.from + min(t.to - t.from, Int((random() * Double(t.to - t.from + 1)).rounded(.down))) }
        for _ in 0..<1000 { // a timeline that never shows anything ends here
            guard var l = stack.popLast() else { break }
            if l.i >= l.steps.count { if l.left != .max { l.left -= 1 }; if l.left > 0 { l.i = 0; stack.append(l) }; continue }
            let s = l.steps[l.i]; l.i += 1; stack.append(l)
            switch s {
            case .play(let c, let t, let speed): if l.play { defer { fresh = false }; return (.clip(c, speed: speed), timeline, fresh) }; stack.append(Level(steps: [s], left: count(t), play: true))
            case .repeat(let m, let t): stack.append(Level(steps: m, left: count(t)))
            case .pick(let m, let id):
                var k = 0; if m.count > 1 { let before = last[id], n = before == nil ? m.count : m.count - 1; k = min(n - 1, Int((random() * Double(n)).rounded(.down))); if let before, k >= before { k += 1 } }
                last[id] = k; stack.append(Level(steps: [m[k]]))
            case .hold(let r): let h = r.lowerBound == r.upperBound ? r.lowerBound : r.lowerBound + random() * (r.upperBound - r.lowerBound); if h > 0 { defer { fresh = false }; return (.hold(h), timeline, fresh) }
            case .wait: l.i -= 1; stack[stack.count - 1] = l; defer { fresh = false }; return (.hold(.infinity), timeline, fresh) // and the same again, whoever asks
            case .go(let n): start(n)
            }
        }
        stack = []; return nil
    }
}
