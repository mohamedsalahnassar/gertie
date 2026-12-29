import CoreGraphics
import CoreVideo
import Foundation

/// A film that was opened and found good: its tag was understood and a picture came out of it.
public struct GertieFilm: @unchecked Sendable, Equatable {
    /// nil: it did not come from a file
    public let url: URL?
    /// nil: a plain video. It repeats from end to end, without transparency
    public let tag: GertieTag?
    /// The picture that stands for the timeline "main", with its transparency. Shown when nothing should move, or when the film cannot be played
    public let poster: CGImage
    /// The picture with which "main" begins. Shown until the film is ready
    let opening: CGImage
    /// The colour of text that can be read on the upper half of the film
    public let ink: GertieTag.Ink
    /// The size of the picture in pixels, upright
    public var size: CGSize { CGSize(width: poster.width, height: poster.height) }
    let strip: Strip, plan: GertieTag

    public static func == (a: Self, b: Self) -> Bool { a.poster === b.poster || a.url == b.url && a.tag == b.tag && a.strip.data == b.strip.data }

    /// Opens a file on this device. If this throws, keep whatever is on the screen.
    public static func open(_ url: URL) async throws -> GertieFilm { try await Task.detached(priority: .userInitiated) { try GertieFilm(try Strip(url), url) }.value }
    /// Opens a film that is in memory, for example one that the app has downloaded or unpacked itself
    public static func open(_ data: Data) async throws -> GertieFilm { try await Task.detached(priority: .userInitiated) { try GertieFilm(try Strip(data), nil) }.value }

    private init(_ strip: Strip, _ url: URL?) throws {
        let tag = try strip.tag(), plan = try tag ?? strip.plain
        try plan.check(strip); let poster = try Self.picture(strip, plan, plan.still(), tag == nil)
        opening = plan.opening() == plan.still() ? poster : try Self.picture(strip, plan, plan.opening(), tag == nil)
        self.url = url; self.tag = tag; self.poster = poster; self.strip = strip; self.plan = plan; ink = tag?.ink ?? (Self.brightness(poster) > 140 ? .dark : .light)
    }

    /// The names of what can be played
    public var timelines: [String] { plan.timelines.keys.sorted() }
    /// The picture that stands for a timeline when nothing should move. Throws when the film has none of this name
    public func still(of timeline: String) async throws -> CGImage {
        guard plan.timelines[timeline] != nil else { throw GertieError.noTimeline(timeline) }
        return try await picture(plan.still(timeline))
    }
    func picture(_ frame: Int) async throws -> CGImage { try await Task.detached(priority: .userInitiated) { try Self.picture(strip, plan, frame, tag == nil) }.value }
    /// The picture of a frame, if it is there already
    func atHand(_ frame: Int) -> CGImage? { frame == plan.opening() ? opening : frame == plan.still() ? poster : nil }

    private static func picture(_ strip: Strip, _ plan: GertieTag, _ frame: Int, _ plain: Bool) throws -> CGImage {
        let g = strip.groups.last { $0.first <= frame }!, one = try GertieTag(json: #"{"gertie":1,"fps":30,"loop":[\#(g.first),\#(g.end)]}"#)
        let painter = try Painter(plan, strip, plain: plain), decoder = Reel(raw: strip, one); defer { decoder.close() }; var p: CVPixelBuffer?
        do { while let n = try decoder.next(before: Double(frame - g.first + 1) / 30 - 0.001) { p = n.picture; if n.at >= Double(frame - g.first) / 30 - 0.001 { break } } } catch is Reel.Damaged { throw GertieError.unreadable }
        guard let p else { throw GertieError.unreadable }; let b = try painter.paint(p)
        CVPixelBufferLockBaseAddress(b, .readOnly); defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
        func image(_ space: CGColorSpace) -> CGImage? { CGContext(data: CVPixelBufferGetBaseAddress(b), width: CVPixelBufferGetWidth(b), height: CVPixelBufferGetHeight(b), bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(b), space: space, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)?.makeImage() }
        guard let i = image(painter.space) ?? image(CGColorSpace(name: CGColorSpace.sRGB)!) else { throw GertieError.unreadable }
        return i
    }

    private static func brightness(_ i: CGImage) -> Double {
        var px: [UInt8] = [0, 0, 0, 0]
        guard let top = i.cropping(to: CGRect(x: 0, y: 0, width: i.width, height: max(1, i.height / 2))), let c = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 0 }
        c.interpolationQuality = .medium; c.draw(top, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return 0.299 * Double(px[0]) + 0.587 * Double(px[1]) + 0.114 * Double(px[2])
    }
}
