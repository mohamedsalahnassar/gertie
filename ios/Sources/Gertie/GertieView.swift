#if canImport(UIKit) && !os(watchOS)
import AVFoundation
import SwiftUI
import UIKit

/// Shows a film. The app's own background is seen through wherever the film says so.
///
///     let view = GertieView()
///     view.film = try await GertieFilm.open(url)      // plays the timeline "main"
///     view.onEnd = { name in ... }
///     view.play("done")                               // moves on when the clip that is playing has ended
///
/// It rests by itself when it is off the window or scrolled away, when the app is in the background, with Reduce Motion and in Low Power Mode. With the last two a still picture stands for each timeline,
/// and the cues and the end are reported at once, so an app that waits for them goes on. Only what is asked for in answer to such a report comes after the time it would have played, at least a second,
/// so that `onEnd = { play("main") }` does not spin. It cannot know that something covers it: see `isActive`.
public final class GertieView: UIView {
    /// The film on the screen. A new one starts with its timeline "main", and the picture of the old one stays until the first of the new one is there. nil takes the film away, and its picture at once
    public var film: GertieFilm? { get { shown } set { if newValue != shown { show(newValue) } } }
    /// Set to false while something else covers the view. That it was scrolled away it sees for itself
    public var isActive = true { didSet { if isActive != oldValue { update() } } }
    /// How the film fills the view. The same modes as for a picture
    public var gravity: AVLayerVideoGravity = .resizeAspectFill { didSet { player.gravity = gravity; poster.contentsGravity = gravity == .resize ? .resize : gravity == .resizeAspect ? .resizeAspect : .resizeAspectFill } }
    /// The timeline that is playing, or the last one that played
    public private(set) var timeline = "main"
    /// A timeline begins, by `play` or by a "go" in the file
    public var onTimeline: ((String) -> Void)?
    /// A clip begins, also when it repeats. For labels and for finding mistakes; for sounds and the like use `onCue`
    public var onClip: ((String) -> Void)?
    /// A frame that the file has named is shown
    public var onCue: ((String) -> Void)?
    /// A timeline has come to its end, and its last picture stays
    public var onEnd: ((String) -> Void)?
    /// Called when a film cannot be played. Its poster stays on the screen
    public var onError: ((Error) -> Void)?
    /// What was measured since the film was put in
    public var readings: GertieReadings { player.readings }
    let player = GertiePlayer()
    private let poster = CALayer()
    private var shown: GertieFilm?, loaded = false, ready = false, ended = false, wish = ("main", 0), resting = false, running = false, failed = false, announced = false, asked: String?, told = Set<String>(), turn = 0, answers = 0.0, looking: Task<Void, Never>?, watch: Timer?

    public override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false; isAccessibilityElement = false; accessibilityElementsHidden = true; clipsToBounds = true
        poster.contentsGravity = .resizeAspectFill
        layer.addSublayer(player.layer); layer.addSublayer(poster)
        swap(toFilm: false)
        player.onReady = { [weak self] in guard let self else { return }; self.ready = true; self.looking?.cancel(); self.swap(toFilm: true) }
        player.onWait = { [weak self] in guard let self, !self.ready else { return }; self.open() }
        player.onTimeline = { [weak self] n in self?.begins(n); self?.announced = true; self?.onTimeline?(n) }
        player.onClip = { [weak self] n in self?.onClip?(n) }
        player.onCue = { [weak self] n in self?.told.insert(n); self?.onCue?(n) }
        player.onEnd = { [weak self] n in guard let self else { return }; self.ended = self.asked == nil; self.onEnd?(n) }
        player.onError = { [weak self] e in guard let self else { return }; self.looking?.cancel(); self.loaded = false; self.running = false; self.failed = true; self.stand(self.shown?.poster); self.onError?(e) }
        let c = NotificationCenter.default
        for n in [UIScene.didEnterBackgroundNotification, UIScene.willEnterForegroundNotification, UIScene.didActivateNotification, UIApplication.didEnterBackgroundNotification, UIApplication.willEnterForegroundNotification, UIApplication.didBecomeActiveNotification, UIAccessibility.reduceMotionStatusDidChangeNotification, Notification.Name.NSProcessInfoPowerStateDidChange] { c.addObserver(self, selector: #selector(changed), name: n, object: nil) }
    }
    public required init?(coder: NSCoder) { fatalError("not from a storyboard") }

    /// The same as setting `film` and calling `play`, but it may be called as often as you like and only does something when a value is another one. For cells and other code that describes what should be there.
    /// Change `replay` to play the same timeline once more. A new film starts with `timeline` at once, or with "main" if it has none of this name
    public func show(_ film: GertieFilm?, timeline: String = "main", replay: Int = 0, now: Bool = false) {
        let before = wish; wish = (timeline, replay)
        if film != shown { put(film, timeline) } else if film != nil, before != wish { play(timeline, now: now) }
    }
    private func put(_ film: GertieFilm?, _ name: String) {
        let before = shown != nil && (player.layer.opacity == 1 || poster.contents != nil) // something is on the screen that can stay
        looking?.cancel(); turn += 1; shown = film; loaded = false; resting = false; running = false; failed = false
        begins(film?.plan.timelines[name] == nil ? "main" : name); invalidateIntrinsicContentSize()
        if film != nil, before { player.leave() } else { stand(film.flatMap { $0.atHand($0.plan.opening(timeline)) }) } // the old film is not decoded any more, but its picture stays
        update(); if !resting, before ? !loaded : poster.contents == nil { open() }
    }
    /// The picture with which the timeline begins, for as long as the film itself shows none
    private func open() {
        looking?.cancel(); guard let film else { return }; let first = film.plan.opening(timeline)
        if let i = film.atHand(first) { stand(i) } else { looking = Task { [weak self] in let i = try? await film.picture(first); if !Task.isCancelled { self?.stand(i ?? film.poster) } } }
    }
    /// A picture in place of what was there, that of the film or another one
    private func stand(_ i: CGImage?) { set(i); swap(toFilm: false); if !loaded { player.stop() } }

    /// Another timeline of the film. It begins when the clip that is playing has ended, or at once with `now`. False when the film has none of this name
    @discardableResult public func play(_ name: String = "main", now: Bool = false) -> Bool {
        guard let film, film.plan.timelines[name] != nil else { return false }
        if loaded, now, !ready { begins(name); looking?.cancel(); player.load(film, timeline: name); if player.layer.opacity == 0, poster.contents == nil { open() }; return true } // nothing was shown yet, so nothing of the other timeline shall be
        if loaded { ended = false; asked = name; return player.play(name, now: now) }
        begins(name); failed = false; if still { rest(on: name) } else { update(); if !loaded { open() } }
        return true
    }

    // the size of the film itself, for layouts that ask. One point is one third of the pixels, or what the screen says
    public override var intrinsicContentSize: CGSize { film.map { let s = max(1, traitCollection.displayScale); return CGSize(width: $0.size.width / s, height: $0.size.height / s) } ?? CGSize(width: UIView.noIntrinsicMetric, height: UIView.noIntrinsicMetric) }
    public override func layoutSubviews() { super.layoutSubviews(); CATransaction.begin(); CATransaction.setDisableActions(true); player.layer.frame = bounds; poster.frame = bounds; CATransaction.commit(); update() }
    public override func didMoveToWindow() { super.didMoveToWindow(); failed = false; update() }
    // twice: going away has to be dealt with before the app is put to sleep, and coming back is only true a moment after it was announced. Some of these do not come on the main thread
    @objc nonisolated private func changed() {
        if Thread.isMainThread { MainActor.assumeIsolated { update() } }
        DispatchQueue.main.async { [weak self] in self?.failed = false; self?.update() }
    }

    /// For tests: the simulator has no Low Power Mode
    static var calm: Bool?
    private var still: Bool { Self.calm ?? (UIAccessibility.isReduceMotionEnabled || ProcessInfo.processInfo.isLowPowerModeEnabled) }
    private var seen: Bool { guard isActive, let window, near(window) else { return false }; return window.windowScene.map { $0.activationState != .background } ?? (UIApplication.shared.applicationState != .background) }

    /// On the screen or close to it. Lists keep more in the window than can be seen
    private func near(_ window: UIWindow) -> Bool {
        guard !bounds.isEmpty else { return false }; var r = bounds.insetBy(dx: -100, dy: -100), v: UIView = self
        while let up = v.superview { r = v.convert(r, to: up); if up is UIScrollView || up === window, !r.intersects(up.bounds) { return false }; v = up }
        return true
    }
    /// Nothing tells a view that it was scrolled, so it looks five times a second while there is a film that could play
    private func look() {
        guard film != nil, isActive, window != nil, !still else { watch?.invalidate(); watch = nil; return }
        guard watch == nil else { return }
        let t = Timer(timeInterval: 0.2, repeats: true) { [weak self] t in guard let self else { return t.invalidate() }; MainActor.assumeIsolated { self.update() } }
        t.tolerance = 0.05; RunLoop.main.add(t, forMode: .common); watch = t
    }

    private func begins(_ name: String) { timeline = name; asked = nil; ended = false; announced = false; told = [] }
    private func swap(toFilm: Bool) { CATransaction.begin(); CATransaction.setDisableActions(true); player.layer.opacity = toFilm ? 1 : 0; poster.opacity = toFilm ? 0 : 1; CATransaction.commit() }
    private func set(_ i: CGImage?) { CATransaction.begin(); CATransaction.setDisableActions(true); poster.contents = i; CATransaction.commit() }

    /// Nothing moves: a still picture for the timeline, and the app hears at once what it might wait for
    private func rest(on name: String) {
        guard let film else { return }; resting = true; looking?.cancel(); turn += 1; let mine = turn
        if name == "main" { stand(film.poster) } else { looking = Task { [weak self] in let i = try? await film.still(of: name); if !Task.isCancelled { self?.stand(i ?? film.poster) } } }
        let long = film.plan.lasts(name), wait = CACurrentMediaTime() < answers ? max(1, long.isFinite ? long : 0) : 0
        DispatchQueue.main.async { [weak self] in
            guard let self, self.turn == mine, self.resting else { return }
            if !self.announced { self.announced = true; self.report { self.onTimeline?(name) } }
            if wait == 0 { self.finish(name, mine) } else { DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in self?.finish(name, mine) } }
        }
    }
    private func finish(_ name: String, _ mine: Int) {
        guard let film, turn == mine, resting else { return }
        for c in film.plan.cuesOnTheWay(name) where turn == mine && !told.contains(c) { told.insert(c); report { onCue?(c) } }
        if turn == mine, !ended, film.plan.lasts(name).isFinite { ended = true; report { onEnd?(name) } }
    }
    /// What the app asks for meanwhile is an answer to this, and also what comes right after: SwiftUI hands a change on only when the call has returned
    private func report(_ f: () -> Void) { answers = .infinity; f(); answers = CACurrentMediaTime() + 0.1 }

    private func update() {
        look(); guard let film else { return }
        if still { if loaded { player.leave(); loaded = false; running = false; if let asked { begins(asked) } }; if seen, !resting { rest(on: timeline) }; return }
        guard seen else { if running { running = false; player.pause() }; return }
        if resting { resting = false; looking?.cancel(); if ended { return } } // it ended while nothing moved, and its last picture is there
        if !loaded {
            if ended || failed { return }; loaded = true; ready = false; player.load(film, timeline: timeline)
        }
        if !running { running = true; player.resume() }
    }
}

/// The same for SwiftUI. Give it a frame, or a shape with `.aspectRatio(film.size, contentMode: .fit)`.
///
///     GertieFilmView(film, timeline: paid ? "done" : "main")
///         .onEnd { name in if name == "done" { close() } }
///
/// Another name for `timeline` moves on when the clip that is playing has ended, or at once with `now`. Change the number `replay` to play the same timeline once more.
public struct GertieFilmView: UIViewRepresentable {
    let film: GertieFilm?, timeline: String, replay: Int, now: Bool, isActive: Bool
    private var starts, clip, cue, end: ((String) -> Void)?, error: ((Error) -> Void)?
    /// isActive: false while something covers the film
    public init(_ film: GertieFilm?, timeline: String = "main", replay: Int = 0, now: Bool = false, isActive: Bool = true) { self.film = film; self.timeline = timeline; self.replay = replay; self.now = now; self.isActive = isActive }
    /// A timeline begins, by its name here or by a "go" in the file
    public func onTimeline(_ f: @escaping (String) -> Void) -> Self { var v = self; v.starts = f; return v }
    /// A clip begins, also when it repeats
    public func onClip(_ f: @escaping (String) -> Void) -> Self { var v = self; v.clip = f; return v }
    /// A frame that the file has named is shown
    public func onCue(_ f: @escaping (String) -> Void) -> Self { var v = self; v.cue = f; return v }
    /// A timeline has come to its end, and its last picture stays
    public func onEnd(_ f: @escaping (String) -> Void) -> Self { var v = self; v.end = f; return v }
    /// The film cannot be played. Its poster stays on the screen
    public func onError(_ f: @escaping (Error) -> Void) -> Self { var v = self; v.error = f; return v }

    public func makeUIView(context: Context) -> GertieView { let v = GertieView(); v.setContentCompressionResistancePriority(.defaultLow, for: .horizontal); v.setContentCompressionResistancePriority(.defaultLow, for: .vertical); return v }
    public func updateUIView(_ v: GertieView, context: Context) {
        v.onTimeline = starts; v.onClip = clip; v.onCue = cue; v.onEnd = end; v.onError = error; v.isActive = isActive
        v.show(film, timeline: timeline, replay: replay, now: now)
    }
    public static func dismantleUIView(_ v: GertieView, coordinator: ()) { v.film = nil }
}
#endif
