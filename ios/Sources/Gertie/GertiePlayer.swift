import AVFoundation
import QuartzCore

/// Plays a film the way its tag says, into a layer. `GertieView` is easier to use; take this one for a layer tree of your own.
/// Pictures are decoded by the video chip and masked by the graphics chip, never on the main thread.
@MainActor public final class GertiePlayer {
    public let layer = AVPlayerLayer()
    /// Called once for each film, when its first picture is ready to be seen
    public var onReady: (() -> Void)?
    private let player = AVPlayer()
    private var watch: NSKeyValueObservation?
    private var end: NSObjectProtocol?

    public init() {
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        player.allowsExternalPlayback = false
        player.automaticallyWaitsToMinimizeStalling = false
        layer.player = player
        layer.videoGravity = .resizeAspectFill
        layer.isOpaque = false
        layer.pixelBufferAttributes = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA] // or the transparency is lost
        watch = layer.observe(\.isReadyForDisplay) { [weak self] _, _ in DispatchQueue.main.async { guard let self, self.layer.isReadyForDisplay else { return }; self.onReady?(); self.onReady = nil } }
    }
    deinit { if let end { NotificationCenter.default.removeObserver(end) } }

    public func load(_ film: GertieFilm) async throws {
        let (item, again) = try await Self.item(film)
        try Task.checkCancellation()
        if let end { NotificationCenter.default.removeObserver(end) }
        player.actionAtItemEnd = .pause; player.replaceCurrentItem(with: item)
        end = again.map { start in NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.player.seek(to: start, toleranceBefore: .zero, toleranceAfter: .zero); self?.player.play() } } }
    }

    /// The loop is laid out many times in a row on one timeline. There is no gap between two rounds, and nothing for the app to do while it plays.
    /// Returns where to go on after the last round, an hour or so later
    static func item(_ film: GertieFilm) async throws -> (AVPlayerItem, CMTime?) {
        let asset = AVURLAsset(url: film.url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw GertieError.unreadable }
        let (all, size) = try await track.load(.timeRange, .naturalSize), line = AVMutableComposition(), tag = film.tag
        guard all.duration > .zero, let out = line.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else { throw GertieError.unreadable }
        if let tag { try tag.check(length: all.duration, size: size) }
        if let r = tag?.intro { try out.insertTimeRange(tag!.range(r).intersection(all), of: track, at: .zero) }
        var again: CMTime?
        if let loop = tag == nil ? all : tag!.loop.map({ tag!.range($0).intersection(all) }) {
            again = line.duration
            for _ in 0..<max(2, Int((3600 / loop.duration.seconds).rounded(.up))) { try out.insertTimeRange(loop, of: track, at: line.duration) }
        }
        let item = AVPlayerItem(asset: line)
        if let tag, tag.mask != nil || tag.color != nil {
            let v = AVMutableVideoComposition(), box = tag.color ?? CGRect(origin: .zero, size: size)
            v.customVideoCompositorClass = MaskCompositor.self; v.frameDuration = CMTime(value: 1, timescale: CMTimeScale(tag.fps)); v.renderSize = box.size
            v.instructions = [MaskInstruction(time: CMTimeRange(start: .zero, duration: line.duration), track: out.trackID, size: size, color: box, mask: tag.mask)]
            item.videoComposition = v
        }
        return (item, again)
    }

    public func play() { player.play() }
    public func pause() { player.pause() }
    /// Takes the film away and gives the decoder back
    public func stop() { player.pause(); player.replaceCurrentItem(with: nil); if let end { NotificationCenter.default.removeObserver(end) }; end = nil }
    public var isPlaying: Bool { player.rate > 0 }
    /// Seconds since the start, all rounds counted
    public var seconds: Double { player.currentTime().seconds }
    /// For measuring
    public var currentItem: AVPlayerItem? { player.currentItem }
}
