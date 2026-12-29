import CoreMedia
import Foundation

/// The strip of frames in an mp4: where each one lies in the file, and which groups can be decoded on their own.
/// Read directly, because playing clips in any order needs the frames themselves and not a player that owns the file. Every number is checked, since films come from outside.
struct Strip: @unchecked Sendable {
    struct Sample { let at, size, index: Int } // in the order of decoding; index is the place when shown
    /// Frames that need nothing from outside: a key frame and what leans on it
    struct Group { let first, end: Int; let samples: Range<Int> }
    let data: Data, width, height: Int, frames: Int
    /// Frames a second, on average. For videos without a tag
    let rate: Double
    /// Phones film lying down and note how far the picture has to be turned: 0, 90, 180 or 270 degrees, clockwise
    let turned: Int
    /// The size when it is upright
    var across: Int { turned % 180 == 0 ? width : height }
    var down: Int { turned % 180 == 0 ? height : width }
    /// What the numbers of the colours mean: the code of the matrix, and the space they are in where the file says so
    let matrix: Int, space: CGColorSpace?
    let samples: [Sample], groups: [Group], format: CMVideoFormatDescription
    private let comment: Data?

    init(_ url: URL) throws {
        guard let d = try? Data(contentsOf: url, options: .mappedIfSafe) else { throw GertieError.unreadable }; try self.init(d)
    }

    init(_ d: Data) throws {
        typealias Box = Range<Int>
        let end = d.count, bad = GertieError.unreadable
        func u32(_ i: Int) throws -> Int { guard i >= 0, i + 4 <= end else { throw bad }; return Int(d[d.startIndex + i]) << 24 | Int(d[d.startIndex + i + 1]) << 16 | Int(d[d.startIndex + i + 2]) << 8 | Int(d[d.startIndex + i + 3]) }
        func u16(_ i: Int) throws -> Int { guard i >= 0, i + 2 <= end else { throw bad }; return Int(d[d.startIndex + i]) << 8 | Int(d[d.startIndex + i + 1]) }
        func boxes(_ b: Box, _ skip: Int = 0) -> [(name: String, box: Box)] {
            var out: [(String, Box)] = [], at = b.lowerBound + skip
            while at + 8 <= b.upperBound {
                guard var size = try? u32(at), let n = String(data: d.subdata(in: d.startIndex + at + 4..<d.startIndex + at + 8), encoding: .isoLatin1) else { break }
                var head = 8; if size == 1 { guard let a = try? u32(at + 8), let b = try? u32(at + 12) else { break }; size = a << 32 | b; head = 16 } else if size == 0 { size = b.upperBound - at }
                guard size >= head, size <= b.upperBound - at else { break }; out.append((n, at + head..<at + size)); at += size
            }
            return out
        }
        func box(_ b: Box?, _ path: String...) -> Box? { path.reduce(b) { b, n in b.flatMap { b in boxes(b).first { $0.name == n }?.box } } }
        guard let moov = box(0..<end, "moov") else { throw bad }

        // moov / udta / meta / ilst / ©cmt / data
        if let meta = box(moov, "udta", "meta"), let list = boxes(meta, 4).first(where: { $0.name == "ilst" })?.box ?? box(meta, "ilst"), let c = box(list, "\u{A9}cmt", "data"), c.count > 8 {
            comment = d.subdata(in: d.startIndex + c.lowerBound + 8..<d.startIndex + min(c.upperBound, c.lowerBound + 8 + 65_537))
        } else { comment = nil }

        var found: (Box, Box)?, upright: Box?
        for t in boxes(moov) where t.name == "trak" { if let m = box(t.box, "mdia"), let h = box(m, "hdlr"), try u32(h.lowerBound + 8) == 0x76696465, let s = box(m, "minf", "stbl") { found = (m, s); upright = box(t.box, "tkhd"); break } } // "vide"
        guard let (mdia, stbl) = found, let mdhd = box(mdia, "mdhd"), let stsd = box(stbl, "stsd"), let entry = boxes(stsd, 8).first, let stsz = box(stbl, "stsz"), let stsc = box(stbl, "stsc"), let stts = box(stbl, "stts") else { throw bad }
        let scale = try u32(mdhd.lowerBound + (try u32(mdhd.lowerBound) >> 24 == 1 ? 20 : 12)); guard scale > 0 else { throw bad }

        // the matrix of the track: two of its numbers say how it is turned
        if let h = upright, h.count >= 84 {
            let m = h.lowerBound + (try u32(h.lowerBound) >> 24 == 1 ? 52 : 40), x = Int32(truncatingIfNeeded: try u32(m)), y = Int32(truncatingIfNeeded: try u32(m + 4))
            turned = x == 0 && y > 0 ? 90 : x == 0 && y < 0 ? 270 : x < 0 && y == 0 ? 180 : 0
        } else { turned = 0 }

        // which codec, and what its decoder has to know first
        let codec: (type: CMVideoCodecType, atom: String)
        switch entry.name { case "avc1", "avc3": codec = (kCMVideoCodecType_H264, "avcC"); case "hvc1", "hev1": codec = (kCMVideoCodecType_HEVC, "hvcC"); default: throw bad }
        width = try u16(entry.box.lowerBound + 24); height = try u16(entry.box.lowerBound + 26)
        guard width > 0, height > 0, width <= 8192, height <= 8192, let conf = boxes(entry.box, 78).first(where: { $0.name == codec.atom })?.box, !conf.isEmpty else { throw bad }
        var more: [CFString: Any] = [kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms: [codec.atom: d.subdata(in: d.startIndex + conf.lowerBound..<d.startIndex + conf.upperBound)]]
        // what the numbers of the colours mean. Without it the system takes them for those of old television
        var meaning = height >= 720 ? (1, 1, 1) : nil as (Int, Int, Int)?
        if let c = boxes(entry.box, 78).first(where: { $0.name == "colr" })?.box, c.count >= 10, try u32(c.lowerBound) == 0x6E636C78 { meaning = (try u16(c.lowerBound + 4), try u16(c.lowerBound + 6), try u16(c.lowerBound + 8)) } // "nclx"
        matrix = meaning?.2 ?? 6
        if let (p, t, m) = meaning {
            more[kCMFormatDescriptionExtension_ColorPrimaries] = CVColorPrimariesGetStringForIntegerCodePoint(Int32(p))?.takeUnretainedValue()
            more[kCMFormatDescriptionExtension_TransferFunction] = CVTransferFunctionGetStringForIntegerCodePoint(Int32(t))?.takeUnretainedValue()
            more[kCMFormatDescriptionExtension_YCbCrMatrix] = CVYCbCrMatrixGetStringForIntegerCodePoint(Int32(m))?.takeUnretainedValue()
        }
        space = CVImageBufferCreateColorSpaceFromAttachments(more as CFDictionary)?.takeRetainedValue()
        var f: CMVideoFormatDescription?; guard CMVideoFormatDescriptionCreate(allocator: nil, codecType: codec.type, width: Int32(width), height: Int32(height), extensions: more as CFDictionary, formatDescriptionOut: &f) == noErr, let f else { throw bad }

        // sizes, places and times
        let same = try u32(stsz.lowerBound + 4), n = try u32(stsz.lowerBound + 8); guard n > 0, n <= 200_000, same > 0 || stsz.count >= 12 + 4 * n else { throw bad }
        let wide = box(stbl, "co64"); guard let chunks = wide ?? box(stbl, "stco") else { throw bad }
        let m = try u32(chunks.lowerBound + 4), step = wide == nil ? 4 : 8; guard m > 0, chunks.count >= 8 + step * m, try u32(stsc.lowerBound + 4) > 0 else { throw bad }
        var place: [Int] = []; place.reserveCapacity(n)
        let runs = try u32(stsc.lowerBound + 4); guard stsc.count >= 8 + 12 * runs else { throw bad }
        var size: [Int] = []; size.reserveCapacity(n); for i in 0..<n { size.append(same > 0 ? same : try u32(stsz.lowerBound + 12 + 4 * i)) }
        for r in 0..<runs {
            let from = try u32(stsc.lowerBound + 8 + 12 * r), per = try u32(stsc.lowerBound + 12 + 12 * r), to = r + 1 < runs ? try u32(stsc.lowerBound + 20 + 12 * r) : m + 1
            guard from >= 1, to > from, to <= m + 1, per > 0 else { throw bad }
            for c in from..<to { var at = wide == nil ? try u32(chunks.lowerBound + 8 + 4 * (c - 1)) : try u32(chunks.lowerBound + 8 + 8 * (c - 1)) << 32 | (try u32(chunks.lowerBound + 12 + 8 * (c - 1))); for _ in 0..<min(per, n - place.count) { place.append(at); at &+= size[place.count - 1] } }
        }
        guard place.count == n, zip(place, size).allSatisfy({ $0 >= 0 && $1 > 0 && $0 <= end - $1 }) else { throw bad }
        var time: [Int] = [], t = 0; time.reserveCapacity(n)
        for i in 0..<min(try u32(stts.lowerBound + 4), stts.count / 8) { let c = try u32(stts.lowerBound + 8 + 8 * i), v = try u32(stts.lowerBound + 12 + 8 * i); for _ in 0..<min(c, n - time.count) { time.append(t); t += v }; if time.count == n { break } }
        guard time.count == n, t > 0 else { throw bad }; rate = Double(n) * Double(scale) / Double(t)
        if let ctts = box(stbl, "ctts") { var i = 0; for e in 0..<min(try u32(ctts.lowerBound + 4), ctts.count / 8) { let c = try u32(ctts.lowerBound + 8 + 8 * e), v = Int(Int32(truncatingIfNeeded: try u32(ctts.lowerBound + 12 + 8 * e))); for _ in 0..<min(c, n - i) { time[i] += v; i += 1 }; if i == n { break } } }
        var keys = [Int](); if let stss = box(stbl, "stss") { for i in 0..<min(n, try u32(stss.lowerBound + 4)) { keys.append(try u32(stss.lowerBound + 8 + 4 * i) - 1) } } else { keys = Array(0..<n) }
        guard keys.first == 0, zip(keys, keys.dropFirst()).allSatisfy(<), keys.last! < n else { throw bad }

        // a frame is known by its place in the order of showing. Times in the file may start anywhere
        var index = [Int](repeating: 0, count: n); for (i, s) in (0..<n).sorted(by: { (time[$0], $0) < (time[$1], $1) }).enumerated() { index[s] = i }
        samples = (0..<n).map { Sample(at: place[$0], size: size[$0], index: index[$0]) }
        // key frames whose followers are all shown after everything before them. Others cannot be jumped to
        var highest = -1, g: [Group] = [], from = 0, next = 0
        for (i, s) in samples.enumerated() {
            if i > 0, next + 1 < keys.count, keys[next + 1] == i { next += 1; if highest == i - 1, s.index == i { g.append(Group(first: samples[from].index, end: i, samples: from..<i)); from = i } }
            highest = max(highest, s.index)
        }
        g.append(Group(first: from, end: n, samples: from..<n)); guard samples[0].index == 0, g.allSatisfy({ $0.first == $0.samples.lowerBound }) else { throw bad }
        groups = g; frames = n; format = f; data = d
    }

    /// The group that begins at this frame
    func group(at frame: Int) -> Int? { var a = 0, b = groups.count - 1; while a <= b { let m = (a + b) / 2; if groups[m].first == frame { return m }; if groups[m].first < frame { a = m + 1 } else { b = m - 1 } }; return nil }

    func tag() throws -> GertieTag? { try comment.flatMap(Self.tag) }
    /// The tag in a comment, or nil when it is something else. One that begins as a tag and is damaged, too long or not UTF-8 is an error, never a plain video
    static func tag(_ comment: Data) throws -> GertieTag? {
        guard comment.first(where: { ![32, 9, 10, 13].contains($0) }) == UInt8(ascii: "{"), comment.prefix(65_537).range(of: Data("\"gertie\"".utf8)) != nil else { return nil }
        guard comment.count <= 65_536, let s = String(data: comment, encoding: .utf8) else { throw GertieError.badTag("not readable") }; return try GertieTag(json: s)
    }
    /// How a video without a tag plays: all of it, again and again
    var plain: GertieTag { get throws { try GertieTag(json: #"{"gertie":1,"fps":\#(max(1, min(120, Int(rate.rounded())))),"loop":[0,\#(frames)]}"#) } }

    func bytes(_ s: Sample) -> Data { data.subdata(in: data.startIndex + s.at..<data.startIndex + s.at + s.size) }
}
