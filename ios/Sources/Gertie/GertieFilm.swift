@preconcurrency import AVFoundation
import CoreImage

/// A film that was opened and found good: its tag was understood and a picture came out of it.
public struct GertieFilm: @unchecked Sendable, Equatable {
    public let url: URL
    /// nil: a plain video. It repeats from end to end, without transparency
    public let tag: GertieTag?
    /// The first picture of the loop, with its transparency. Shown before the film is ready, and in its place when nothing should move
    public let poster: CGImage
    /// The colour of text that can be read on the upper half of the film
    public let ink: GertieTag.Ink

    public static func == (a: Self, b: Self) -> Bool { a.url == b.url && a.tag == b.tag }

    /// Opens a file on this device. If this throws, keep whatever is on the screen.
    public static func open(_ url: URL) async throws -> GertieFilm {
        let asset = AVURLAsset(url: url)
        do {
            guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw GertieError.unreadable }
            let tag = try await GertieTag.read(asset)
            try tag?.check(length: try await track.load(.timeRange).duration, size: try await track.load(.naturalSize))
            let at = tag.map { t in t.loop.map { t.time($0.lowerBound) } ?? t.time(t.intro!.upperBound - 1) } ?? .zero
            let poster = try flatten(try await picture(asset, at), tag)
            return GertieFilm(url: url, tag: tag, poster: poster, ink: tag?.ink ?? (brightness(poster) > 140 ? .dark : .light))
        } catch let e as GertieError { throw e } catch { throw GertieError.unreadable }
    }

    private static func picture(_ asset: AVAsset, _ at: CMTime) async throws -> CGImage {
        let g = AVAssetImageGenerator(asset: asset); g.requestedTimeToleranceBefore = .zero; g.requestedTimeToleranceAfter = .zero
        return try await withCheckedThrowingContinuation { c in
            g.generateCGImagesAsynchronously(forTimes: [NSValue(time: at)]) { _, i, _, _, e in _ = g; if let i { c.resume(returning: i) } else { c.resume(throwing: e ?? GertieError.unreadable) } }
        }
    }

    // numbers are used as they are in the file: with colour management the mask would be bent and a fade would sit too low
    private static let context = CIContext(options: [.workingColorSpace: NSNull(), .cacheIntermediates: false])
    private static func flatten(_ image: CGImage, _ tag: GertieTag?) throws -> CGImage {
        let all = CIImage(cgImage: image, options: [.colorSpace: NSNull()]), h = all.extent.height
        func part(_ r: CGRect) -> CIImage { let q = CGRect(x: r.minX, y: h - r.maxY, width: r.width, height: r.height); return all.cropped(to: q).transformed(by: CGAffineTransform(translationX: -q.minX, y: -q.minY)) }
        let box = tag?.color ?? all.extent; var out = part(box)
        if let m = tag?.mask {
            // just under solid counts as solid, just over clear as clear: video numbers are not exact
            let line = CIVector(x: -0.0102, y: 1.0204, z: 0, w: 0)
            let mask = part(m).clampedToExtent().transformed(by: CGAffineTransform(scaleX: box.width / m.width, y: box.height / m.height))
                .applyingFilter("CIColorPolynomial", parameters: ["inputRedCoefficients": line, "inputGreenCoefficients": line, "inputBlueCoefficients": line])
            out = out.applyingFilter("CIBlendWithMask", parameters: [kCIInputBackgroundImageKey: CIImage.empty(), kCIInputMaskImageKey: mask])
        }
        guard let c = context.createCGImage(out, from: CGRect(origin: .zero, size: box.size), format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)) else { throw GertieError.unreadable }
        return c
    }

    private static func brightness(_ i: CGImage) -> Double {
        var px: [UInt8] = [0, 0, 0, 0]
        guard let top = i.cropping(to: CGRect(x: 0, y: 0, width: i.width, height: max(1, i.height / 2))), let c = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 0 }
        c.interpolationQuality = .medium; c.draw(top, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return 0.299 * Double(px[0]) + 0.587 * Double(px[1]) + 0.114 * Double(px[2])
    }
}
