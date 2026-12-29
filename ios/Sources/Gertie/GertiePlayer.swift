import AVFoundation
import QuartzCore

/// Plays the timelines of a film into a layer. `GertieView` is easier to use; take this one for a layer tree of your own.
/// Pictures are decoded by the video chip and masked by the graphics chip on a queue of their own, a few ahead, and the system shows each at its time. The main thread is not needed while a film plays.
@MainActor public final class GertiePlayer {
    public let layer: CALayer
    /// Called when the first picture of a film is on the screen, also before `resume`
    public var onReady: (() -> Void)?
    /// A timeline begins, by `play` or by a "go" in the file
    public var onTimeline: ((String) -> Void)?
    /// A clip begins, also when it repeats. For labels and for finding mistakes; for sounds and the like use `onCue`
    public var onClip: ((String) -> Void)?
    /// A frame that the file has named is shown
    public var onCue: ((String) -> Void)?
    /// A timeline has come to its end, and its last picture stays
    public var onEnd: ((String) -> Void)?
    /// The film cannot go on
    public var onError: ((Error) -> Void)?
    /// The film begins with a wait: nothing of it is on the screen yet
    var onWait: (() -> Void)?
    private let desk: Desk
    /// What is to be played, also while it loads
    public private(set) var timeline = "main"

    public init() {
        let l = AVSampleBufferDisplayLayer(); l.videoGravity = .resizeAspectFill; l.isOpaque = false; l.preventsDisplaySleepDuringVideoPlayback = false; layer = l; desk = Desk(l)
        desk.tell = { [weak self] run, e in guard let self, run == self.run else { return }
            switch e { case .ready: self.onReady?(); case .waits: self.onWait?(); case .timeline(let n): self.timeline = n; self.onTimeline?(n); case .clip(let n): self.onClip?(n); case .cue(let n): self.onCue?(n); case .end(let n): self.onEnd?(n) } }
        desk.fail = { [weak self] run, e in guard let self, run == self.run else { return }; self.onError?(e) }
    }
    deinit { desk.stop() }
    private var run = 0

    public var gravity: AVLayerVideoGravity { get { (layer as! AVSampleBufferDisplayLayer).videoGravity } set { (layer as! AVSampleBufferDisplayLayer).videoGravity = newValue } }

    /// Puts a film in. The picture that was there stays until the first one of the film is ready, and that one stands until `resume`
    public func load(_ film: GertieFilm, timeline: String = "main") { run += 1; self.timeline = timeline; desk.load(film, timeline, run) }
    /// Another timeline of the same film. It begins when the clip that is playing has ended, or at once with `now`. False when the film has none of this name
    @discardableResult public func play(_ timeline: String = "main", now: Bool = false) -> Bool { desk.play(timeline, now) }
    public func resume() { desk.run(true) }
    public func pause() { desk.run(false) }
    /// Takes the film away and gives the decoder back
    public func stop() { run += 1; desk.stop() }
    /// The same, but its last picture stays
    func leave() { run += 1; desk.stop(keep: true) }
    /// Seconds since the start
    public var seconds: Double { desk.seconds }
    var decoding: Bool { desk.decoding }
    var waiting: Int { desk.waiting }
    /// What was measured since the film was put in
    public var readings: GertieReadings { desk.readings }
}

/// What was measured since a film was put in. For tests and a look at slow phones
public struct GertieReadings: Equatable, Sendable {
    /// Seconds until the first picture was ready. nil: not yet
    public internal(set) var start: Double?
    /// Pictures handed to the system, and how many of them after their time
    public internal(set) var pictures = 0, late = 0
    /// Clips that have begun
    public internal(set) var clips = 0
}

/// The part of the layer that may be used away from the main thread. Since iOS 17 it is an object of its own
private struct Screen: @unchecked Sendable {
    let to: any AVQueuedSampleBufferRendering
    @MainActor init(_ l: AVSampleBufferDisplayLayer) { if #available(iOS 17, macOS 14, tvOS 17, *) { to = l.sampleBufferRenderer } else { to = l } }
    func enqueue(_ b: CMSampleBuffer) { to.enqueue(b) }
    func flush() { to.flush() }
    func clear() { if #available(iOS 17, macOS 14, tvOS 17, *), let r = to as? AVSampleBufferVideoRenderer { r.flush(removingDisplayedImage: true) } else { _ = (to as? NSObject)?.perform(NSSelectorFromString("flushAndRemoveImage")) } }
    var failed: Bool { ((to as? NSObject)?.value(forKey: "status") as? Int) == AVQueuedSampleBufferRenderingStatus.failed.rawValue }
}

/// The work of the player, on a queue of its own
private final class Desk: @unchecked Sendable {
    var tell: (@MainActor (Int, Reel.Event) -> Void)?, fail: (@MainActor (Int, Error) -> Void)?
    private let q = DispatchQueue(label: "gertie", qos: .userInitiated), screen: Screen, clock: CMTimebase
    private var reel: Reel?, id = 0, going = false, wake: DispatchSourceTimer, bell: DispatchSourceTimer
    /// Handed to the system and not surely past: needed again when a timeline is changed at the last moment, and after the app was in the background
    private var sent: [(at: Double, buffer: CMSampleBuffer)] = [], faults = 0, first = true, asked = 0.0
    private let lock = NSLock(); private var names = Set<String>(), counted = GertieReadings(), newest = 0
    /// So much is handed over in advance, in seconds and in pictures. Enough to ride out a busy phone, little enough to hold few pictures, also when a film runs fast
    private let ahead = 0.2, most = 12

    @MainActor init(_ l: AVSampleBufferDisplayLayer) {
        screen = Screen(l); var c: CMTimebase?; CMTimebaseCreateWithSourceClock(allocator: nil, sourceClock: CMClockGetHostTimeClock(), timebaseOut: &c); clock = c!
        l.controlTimebase = clock; wake = DispatchSource.makeTimerSource(queue: q); bell = DispatchSource.makeTimerSource(queue: q)
        wake.setEventHandler { [weak self] in guard let self, let reel = self.reel else { return }; if self.going, !reel.idle { self.fill() } else { reel.rest() } }; bell.setEventHandler { [weak self] in self?.ring(true) }
        for t in [wake, bell] { t.schedule(deadline: .distantFuture); t.activate() }
    }
    deinit { wake.cancel(); bell.cancel() }

    var seconds: Double { max(0, CMTimebaseGetTime(clock).seconds) }
    var decoding: Bool { q.sync { reel?.decoding ?? false } }
    /// Pictures handed over that are still to come
    var waiting: Int { q.sync { let t = seconds; return sent.filter { $0.at > t }.count } }
    var readings: GertieReadings { lock.withLock { counted } }
    private func current(_ run: Int) -> Bool { lock.withLock { newest == run } }

    func load(_ f: GertieFilm, _ timeline: String, _ run: Int) {
        lock.withLock { names = Set(f.plan.timelines.keys); counted = GertieReadings(); newest = run }; asked = CACurrentMediaTime()
        q.async { [self] in
            guard current(run) else { return } // another film was put in meanwhile
            clear(keep: true); id = run; first = true
            do { reel = try Reel(f.strip, f.plan, f.plan.timelines[timeline] == nil ? "main" : timeline, plain: f.tag == nil); fill() } catch { return broken(error) }
            if reel != nil, sent.first.map({ $0.at > 0.001 }) ?? (faults == 0) { DispatchQueue.main.async { MainActor.assumeIsolated { self.tell?(run, .waits) } } }
        }
    }
    func play(_ timeline: String, _ now: Bool) -> Bool {
        guard lock.withLock({ names.contains(timeline) }) else { return false }
        q.async { [self] in
            guard let reel, current(id) else { return }; let t = seconds
            if let from = reel.go(timeline, now: t, atOnce: now) { // pictures from there on were handed over already: take them back
                if sent.contains(where: { $0.at >= from - 0.001 }) { sent.removeAll { $0.at >= from - 0.001 }; screen.flush(); for s in sent where s.at > t { screen.enqueue(s.buffer) } }
            }
            fill()
        }
        return true
    }
    func run(_ on: Bool) {
        q.async { [self] in
            guard on != going else { return }; going = on; faults = 0
            guard on, reel != nil else { CMTimebaseSetRate(clock, rate: 0); ring(); return wake.schedule(deadline: .now() + 1) } // back soon: the decoder is still there
            let t = seconds; screen.flush() // the system may have dropped everything while the app was away
            if let i = sent.lastIndex(where: { $0.at <= t }) { for s in sent[i...] { screen.enqueue(s.buffer) } } else { for s in sent { screen.enqueue(s.buffer) } }
            fill() // starts the clock when the next pictures are there
        }
    }
    func stop(keep: Bool = false) { lock.withLock { names = []; newest = -1 }; q.async { [self] in clear(keep: keep) } }

    private func clear(keep: Bool = false) { reel?.close(); reel = nil; sent = []; faults = 0; if keep { screen.flush() } else { screen.clear() }; CMTimebaseSetRate(clock, rate: 0); CMTimebaseSetTime(clock, time: .zero); wake.schedule(deadline: .distantFuture); bell.schedule(deadline: .distantFuture) }
    private func broken(_ e: Error) { let n = id; reel?.close(); reel = nil; CMTimebaseSetRate(clock, rate: 0); DispatchQueue.main.async { MainActor.assumeIsolated { self.fail?(n, e) } } }

    /// Hands over what is due soon, and sleeps until more is needed
    private func fill() {
        guard let reel else { return }; var t = seconds
        if going, !reel.over, t - reel.laid > 1 { t = reel.laid; CMTimebaseSetTime(clock, time: CMTime(seconds: t, preferredTimescale: 90_000)) } // held up for long: go on from there, do not run after it
        do {
            var ready = sent.filter { $0.at > t }.count
            while ready < most, reel.laid < t + ahead, let n = try reel.next(before: t + ahead) {
                let late = going && n.at < seconds - 0.02; lock.withLock { counted.pictures += 1; if late { counted.late += 1 } }
                if first { first = false; reel.add(.ready, at: n.at + 0.03); let s = CACurrentMediaTime() - asked; lock.withLock { counted.start = s } }
                guard let b = Self.wrap(n.picture, n.at) else { continue }; sent.append((n.at, b)); screen.enqueue(b); if n.at > t { ready += 1 }
            }
            faults = 0
        } catch is Reel.Damaged { return broken(GertieError.unreadable)
        } catch { faults += 1; if faults > 3 { return broken(error) }; reel.rest(); if going { wake.schedule(deadline: .now() + 0.05) }; return }
        if screen.failed { screen.flush(); for s in sent where s.at > t { screen.enqueue(s.buffer) } }
        if let i = sent.lastIndex(where: { $0.at <= t }) { sent.removeFirst(i) } // the one on the screen is kept
        if going, CMTimebaseGetRate(clock) == 0 { CMTimebaseSetRate(clock, rate: 1) }
        wake.schedule(deadline: .now() + (going && !reel.idle ? max(0.01, max(reel.laid - ahead / 2, (reel.laid + t) / 2) - t) : 1)) // with nothing more to do, the decoder goes back after a second
        ring()
    }

    /// Tells the app about everything that is due, and sets the clock for the next
    private func ring(_ rang: Bool = false) {
        guard let reel else { return bell.schedule(deadline: .distantFuture) }; let n = id
        guard going else { // the clock stands. Only that the first picture is there has to be said, when the system had a moment to show it
            guard let at = reel.events.first(where: { $0.what == .ready })?.at, at <= seconds + 0.031 else { return bell.schedule(deadline: .distantFuture) }
            guard rang else { return bell.schedule(deadline: .now() + 0.03) }
            reel.drop(.ready); bell.schedule(deadline: .distantFuture); return DispatchQueue.main.async { MainActor.assumeIsolated { self.tell?(n, .ready) } }
        }
        let due = reel.due(seconds); if !due.isEmpty { let c = due.filter { if case .clip = $0 { return true }; return false }.count; lock.withLock { counted.clips += c }; DispatchQueue.main.async { MainActor.assumeIsolated { for e in due { self.tell?(n, e) } } } }
        bell.schedule(deadline: reel.events.first.map { .now() + max(0.001, $0.at - seconds) } ?? .distantFuture)
    }

    private static func wrap(_ p: CVPixelBuffer, _ at: Double) -> CMSampleBuffer? {
        var f: CMVideoFormatDescription?, b: CMSampleBuffer?; CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: p, formatDescriptionOut: &f); guard let f else { return nil }
        var t = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: CMTime(seconds: at, preferredTimescale: 90_000), decodeTimeStamp: .invalid)
        CMSampleBufferCreateReadyWithImageBuffer(allocator: nil, imageBuffer: p, formatDescription: f, sampleTiming: &t, sampleBufferOut: &b); return b
    }
}
