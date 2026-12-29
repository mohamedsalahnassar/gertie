import CoreMedia
import VideoToolbox

/// Turns a timeline into pictures with their times, one after another, without end if the timeline has none.
/// Clips may follow each other in any order: each begins with a key frame, so the decoder goes from one to the next as if they were one film.
final class Reel {
    struct Run { let timeline: String; let clip: String?; let start: Double; var end: Double }
    /// waits: the film begins with a wait, so its first picture is not due yet
    enum Event: Equatable { case ready, waits, timeline(String), clip(String), cue(String), end(String) }

    /// Too much of the film cannot be decoded. Trying again does not help
    struct Damaged: Error {}

    let strip: Strip, tag: GertieTag
    private(set) var head: Playhead
    /// What was laid out and is not over yet
    private(set) var runs: [Run] = []
    private(set) var events: [(at: Double, what: Event)] = []
    /// Where the next clip will begin
    private(set) var end = 0.0, over = false
    private var session: VTDecompressionSession?
    private let painter: Painter?
    // the clip being decoded: its frames, the next one to hand out, the next one to decode, and pictures that came out before their turn
    private var frames = 0..<0, lost = 0, want = 0, sample = 0, early: [Int: CVPixelBuffer] = [:], begin = 0.0, step = 0.0

    init(_ strip: Strip, _ tag: GertieTag, _ timeline: String = "main", plain: Bool = false, random: @escaping () -> Double = { .random(in: 0..<1) }) throws {
        self.strip = strip; self.tag = tag; head = Playhead(tag, timeline, random: random)
        painter = plain && strip.turned == 0 ? nil : try Painter(tag, strip, plain: plain) // also without a mask: all films get their colours in the same way
    }
    /// The pictures as they lie in the file
    init(raw strip: Strip, _ tag: GertieTag) { self.strip = strip; self.tag = tag; head = Playhead(tag); painter = nil }
    deinit { close() }
    func close() { if let session { VTDecompressionSessionInvalidate(session) }; session = nil; early = [:] }

    /// Everything up to this time is laid out
    var laid: Double { want < frames.upperBound ? begin + Double(want - frames.lowerBound) * step : end }
    var decoding: Bool { session != nil }
    /// Nothing more comes unless another timeline is asked for: it has ended, or waits without end
    var idle: Bool { over || laid == .infinity }

    /// The next picture and when it is due. nil when the timeline is over, or when nothing more is shown before `limit`
    func next(before limit: Double = .infinity) throws -> (at: Double, picture: CVPixelBuffer)? {
        for _ in 0..<1000 { // a timeline may do nothing but wait
            while want < frames.upperBound {
                let i = want
                while early[i] == nil, sample < strip.samples.count, sample < frames.upperBound { try decode(strip.samples[sample]); sample += 1 }
                guard let p = early[i] else { // a damaged picture. The decoder leaves it out and does not complain
                    want += 1; lost += 1; if lost == frames.count || Double(lost) * step > 0.5 { throw Damaged() }; continue
                }
                let done = try painter?.paint(p) ?? p; early[i] = nil; want += 1; lost = 0
                return (begin + Double(i - frames.lowerBound) * step, done)
            }
            if over || end >= limit { return nil }
            guard let (run, timeline, first) = head.next() else { over = true; events.append((end, .end(runs.last?.timeline ?? head.timeline))); return nil }
            if first { events.append((end, .timeline(timeline))) }
            switch run {
            case .hold(let s): if let l = runs.indices.last, runs[l].clip == nil, runs[l].end == end { runs[l].end += s } else { runs.append(Run(timeline: timeline, clip: nil, start: end, end: end + s)) }; end += s
            case .clip(let c, let speed):
                frames = tag.clips[c]!; want = frames.lowerBound; lost = 0; sample = frames.lowerBound; early = [:]; begin = end; step = 1 / (Double(tag.fps) * speed); events.append((begin, .clip(c)))
                for (k, l) in tag.cues { for f in l where frames.contains(f) { events.append((begin + Double(f - frames.lowerBound) * step, .cue(k))) } }
                end += Double(frames.count) * step; runs.append(Run(timeline: timeline, clip: c, start: begin, end: end)); events.sort { $0.at < $1.at }
            }
        }
        return nil
    }

    /// Another timeline, from the end of what is playing at `now`, or at once. Returns the moment from which pictures handed out earlier are wrong, or nil when none are
    func go(_ timeline: String, now: Double, atOnce: Bool) -> Double? {
        let run = runs.last { $0.start <= now + 0.001 }, wait = !atOnce && run?.clip != nil && now < run!.end, from = wait ? run!.end : now
        head.start(timeline)
        if !over, end <= from + 0.001 { return nil } // nothing was laid out beyond that point
        let late = over && end <= from + 0.001
        if !late { runs.removeAll { $0.start >= from - 0.001 }; if let l = runs.indices.last, runs[l].end > from { runs[l].end = from }; frames = 0..<0; want = 0; lost = 0; early = [:] }
        events.removeAll { switch $0.what { case .ready: return false; case .end: return $0.at >= from - 0.05 || over; default: return $0.at >= from - 0.001 } }
        end = late ? max(end, from) : from; over = false
        return late ? nil : from
    }

    /// Everything due by now, taken out
    func due(_ now: Double) -> [Event] { let n = events.prefix { $0.at <= now + 0.004 }.count; let d = events.prefix(n).map(\.what); events.removeFirst(n); runs.removeAll { $0.end < now - 1 }; return d }
    func drop(_ e: Event) { events.removeAll { $0.what == e } }
    func add(_ e: Event, at: Double) { events.append((at, e)); events.sort { $0.at < $1.at } }

    /// Gives the decoder back, or gets over losing it. The next picture is then decoded from the last key frame on
    func rest() { close(); guard want < frames.upperBound else { return }; sample = strip.groups.last { $0.first <= want }!.first }

    private final class Out: @unchecked Sendable { var picture: CVPixelBuffer? }
    private func decode(_ s: Strip.Sample) throws {
        if session == nil {
            let how = [kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, kCVPixelBufferMetalCompatibilityKey: true, kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary
            guard VTDecompressionSessionCreate(allocator: nil, formatDescription: strip.format, decoderSpecification: nil, imageBufferAttributes: how, outputCallback: nil, decompressionSessionOut: &session) == noErr else { throw GertieError.unreadable }
            VTSessionSetProperty(session!, key: kVTDecompressionPropertyKey_RealTime, value: kCFBooleanTrue)
        }
        var block: CMBlockBuffer?, buffer: CMSampleBuffer?, size = s.size
        guard CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: size, blockAllocator: nil, customBlockSource: nil, offsetToData: 0, dataLength: size, flags: 0, blockBufferOut: &block) == noErr, let block,
              strip.bytes(s).withUnsafeBytes({ CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block, offsetIntoDestination: 0, dataLength: size) }) == noErr,
              CMSampleBufferCreateReady(allocator: nil, dataBuffer: block, formatDescription: strip.format, sampleCount: 1, sampleTimingEntryCount: 0, sampleTimingArray: nil, sampleSizeEntryCount: 1, sampleSizeArray: &size, sampleBufferOut: &buffer) == noErr, let buffer else { throw GertieError.unreadable }
        let out = Out()
        let flags: VTDecodeFrameFlags = s.index < want ? ._DoNotOutputFrame : []
        let r = VTDecompressionSessionDecodeFrame(session!, sampleBuffer: buffer, flags: flags, infoFlagsOut: nil) { _, _, p, _, _ in out.picture = p } // comes back when the picture is there
        guard r == noErr else { throw GertieError.unreadable }
        if let p = out.picture, s.index >= want { early[s.index] = p }
    }
}
