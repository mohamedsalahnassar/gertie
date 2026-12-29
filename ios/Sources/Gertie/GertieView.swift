#if canImport(UIKit) && !os(watchOS)
import AVFoundation
import SwiftUI
import UIKit

/// Shows a film. The app's own background is seen through wherever the film says so.
/// It rests by itself when it is off the window, when the app is in the background, with Reduce Motion and in Low Power Mode; with the last two the poster is shown.
public final class GertieView: UIView {
    /// nil takes the film away
    public var film: GertieFilm? { didSet { if film != oldValue { change() } } }
    /// Set to false while something else covers the view, or while it is scrolled away
    public var isActive = true { didSet { if isActive != oldValue { update() } } }
    /// How the film fills the view. The same modes as for a picture
    public var gravity: AVLayerVideoGravity = .resizeAspectFill { didSet { player.layer.videoGravity = gravity; poster.contentsGravity = gravity == .resize ? .resize : gravity == .resizeAspect ? .resizeAspect : .resizeAspectFill } }
    /// Called when a film cannot be played. Its poster stays on the screen
    public var onError: ((Error) -> Void)?
    public let player = GertiePlayer()
    private let poster = CALayer()
    private var loading: Task<Void, Never>?
    private var loaded = false

    public override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false; isAccessibilityElement = false; accessibilityElementsHidden = true; clipsToBounds = true
        poster.contentsGravity = .resizeAspectFill
        layer.addSublayer(player.layer); layer.addSublayer(poster)
        let c = NotificationCenter.default
        for n in [UIApplication.didEnterBackgroundNotification, UIApplication.willEnterForegroundNotification, UIApplication.didBecomeActiveNotification, UIAccessibility.reduceMotionStatusDidChangeNotification, Notification.Name.NSProcessInfoPowerStateDidChange] { c.addObserver(self, selector: #selector(changed), name: n, object: nil) }
    }
    public required init?(coder: NSCoder) { fatalError("not from a storyboard") }

    // the size of the film itself, for layouts that ask. One point is one third of the pixels, or what the screen says
    public override var intrinsicContentSize: CGSize { film.map { let s = max(1, traitCollection.displayScale); return CGSize(width: CGFloat($0.poster.width) / s, height: CGFloat($0.poster.height) / s) } ?? CGSize(width: UIView.noIntrinsicMetric, height: UIView.noIntrinsicMetric) }
    public override func layoutSubviews() { super.layoutSubviews(); CATransaction.begin(); CATransaction.setDisableActions(true); player.layer.frame = bounds; poster.frame = bounds; CATransaction.commit() }
    public override func didMoveToWindow() { super.didMoveToWindow(); update() }
    @objc private func changed() { DispatchQueue.main.async { [weak self] in self?.update() } }

    private var mayMove: Bool { !UIAccessibility.isReduceMotionEnabled && !ProcessInfo.processInfo.isLowPowerModeEnabled }

    private func change() {
        rest(); poster.removeAllAnimations()
        CATransaction.begin(); CATransaction.setDisableActions(true); poster.contents = film?.poster; poster.opacity = 1; player.layer.opacity = 0; CATransaction.commit()
        invalidateIntrinsicContentSize(); update()
    }
    /// The poster comes back, and the decoder is free for others
    private func rest() { loading?.cancel(); loading = nil; loaded = false; player.stop(); CATransaction.begin(); CATransaction.setDisableActions(true); poster.opacity = 1; player.layer.opacity = 0; CATransaction.commit() }

    private func update() {
        guard let film, mayMove else { if loading != nil || loaded { rest() }; return }
        guard isActive, window != nil, UIApplication.shared.applicationState != .background else { return player.pause() }
        if loaded { return player.play() }
        guard loading == nil else { return }
        player.onReady = { [weak self] in guard let self else { return }; self.player.layer.opacity = 1; self.poster.opacity = 0 }
        loading = Task { [weak self, player] in
            do { try await player.load(film); guard let self, !Task.isCancelled else { return }; self.loaded = true; self.loading = nil; self.update() }
            catch { guard let self, !Task.isCancelled else { return }; self.loaded = false; self.onError?(error) }
        }
    }
}

/// The same for SwiftUI: `GertieFilmView(film)`. Give it a frame, or let it take the shape of the film.
public struct GertieFilmView: UIViewRepresentable {
    let film: GertieFilm?, isActive: Bool
    public init(_ film: GertieFilm?, isActive: Bool = true) { self.film = film; self.isActive = isActive }
    public func makeUIView(context: Context) -> GertieView { let v = GertieView(); v.setContentCompressionResistancePriority(.defaultLow, for: .horizontal); v.setContentCompressionResistancePriority(.defaultLow, for: .vertical); return v }
    public func updateUIView(_ v: GertieView, context: Context) { v.film = film; v.isActive = isActive }
    public static func dismantleUIView(_ v: GertieView, coordinator: ()) { v.film = nil }
}
#endif
