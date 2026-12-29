import AVFoundation

/// What a film says about itself. It is one line of JSON in the "comment" of the mp4, described in skills/gertie/references/format.md:
///
///     {"gertie":1,"fps":30,"intro":[0,150],"loop":[150,870],"color":[0,0,1170,600],"mask":[0,608,1170,300],"ink":"light"}
///
/// Frames 0 to 149 play once, then 150 to 869 again and again. The end of a range is not part of it.
public struct GertieTag: Equatable, Sendable {
    public enum Ink: String, Sendable { case light, dark }
    public let fps: Int
    /// Plays once. nil: the loop starts at once
    public let intro: Range<Int>?
    /// Repeats until the film is taken away. nil: the last picture of the intro stays
    public let loop: Range<Int>?
    /// Where the colours are in the picture, in pixels. nil: all of it
    public let color: CGRect?
    /// Where the mask is, white for solid. nil: the film has no transparency
    public let mask: CGRect?
    /// The colour of text that can be read on the film. nil: the file does not say
    public let ink: Ink?

    /// Reads the tag of a file. Returns nil for a plain video without one.
    /// Throws if there is a tag that this version cannot follow, so that the app can keep what it was showing.
    public static func read(from url: URL) async throws -> GertieTag? { try await read(AVURLAsset(url: url)) }

    static func read(_ asset: AVURLAsset) async throws -> GertieTag? {
        for item in try await asset.load(.metadata) where item.identifier == .iTunesMetadataUserComment || item.identifier == .quickTimeMetadataComment || item.identifier == .quickTimeUserDataComment {
            if let text = try await item.load(.stringValue), text.contains("\"gertie\"") { return try GertieTag(json: text) }
        }
        return nil
    }

    private struct Raw: Decodable { let gertie: Int; let fps: Int; let intro, loop: [Int]?; let color, mask: [Double]?; let ink: String? }

    public init(json: String) throws {
        let r: Raw
        do { r = try JSONDecoder().decode(Raw.self, from: Data(json.utf8)) } catch { throw GertieError.badTag("not readable") }
        guard r.gertie == 1 else { throw GertieError.newerTag(r.gertie) }
        guard (1...120).contains(r.fps) else { throw GertieError.badTag("fps") }
        func span(_ a: [Int]?, _ name: String) throws -> Range<Int>? {
            guard let a else { return nil }
            guard a.count == 2, a[0] >= 0, a[0] < a[1] else { throw GertieError.badTag(name) }
            return a[0]..<a[1]
        }
        func rect(_ a: [Double]?, _ name: String) throws -> CGRect? {
            guard let a else { return nil }
            guard a.count == 4, a[0] >= 0, a[1] >= 0, a[2] >= 1, a[3] >= 1, a.allSatisfy({ $0 <= 8192 }) else { throw GertieError.badTag(name) }
            return CGRect(x: a[0], y: a[1], width: a[2], height: a[3])
        }
        fps = r.fps; intro = try span(r.intro, "intro"); loop = try span(r.loop, "loop")
        color = try rect(r.color, "color"); mask = try rect(r.mask, "mask"); ink = r.ink.flatMap(Ink.init)
        guard intro != nil || loop != nil else { throw GertieError.badTag("neither intro nor loop") }
    }

    func time(_ frame: Int) -> CMTime { CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(fps)) }
    func range(_ r: Range<Int>) -> CMTimeRange { CMTimeRange(start: time(r.lowerBound), end: time(r.upperBound)) }

    /// The tag may only name frames and pixels that are there
    func check(length: CMTime, size: CGSize) throws {
        for r in [intro, loop].compactMap({ $0 }) where time(r.upperBound).seconds > length.seconds + 0.5 / Double(fps) { throw GertieError.badTag("frames that are not there") }
        for r in [color, mask].compactMap({ $0 }) where r.maxX > size.width || r.maxY > size.height { throw GertieError.badTag("pixels that are not there") }
    }
}

public enum GertieError: Error, Equatable, Sendable {
    /// The file cannot be played, or no picture comes out of it
    case unreadable
    /// The tag is damaged, or names frames or pixels that are not there
    case badTag(String)
    /// Made for a newer version of this library
    case newerTag(Int)
    /// The download has another size or checksum than announced
    case wrongFile
}
