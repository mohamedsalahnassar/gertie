package dev.gertie

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Bitmap
import android.graphics.Matrix
import android.graphics.RectF
import android.graphics.SurfaceTexture
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.provider.Settings
import android.util.AttributeSet
import android.view.TextureView
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.ImageView
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.Renderer
import androidx.media3.exoplayer.analytics.AnalyticsListener
import androidx.media3.exoplayer.mediacodec.MediaCodecSelector
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.video.MediaCodecVideoRenderer

/**
 * Shows a film. The app's own background is seen through wherever the film says so.
 *
 * It rests by itself while it is not visible or scrolled away, and goes on where it was. It cannot know that something covers it: see [isActive].
 * When animations are switched off, and in battery saver, nothing moves: a still picture stands for each timeline,
 * and the cues and the end are reported at once, so an app that waits for them goes on. If it answers from there with another [play], that one takes the time it would have taken, at least a second.
 *
 * With wrap_content it takes the shape of the film, and with that in both directions also its size: three pixels of the film are one dp. In any other shape [fit] decides.
 * Everything here belongs to the main thread, and everything it calls is called there, never before the call that caused it has returned.
 */
@androidx.annotation.OptIn(UnstableApi::class)
class GertieView @JvmOverloads constructor(context: Context, attrs: AttributeSet? = null) : FrameLayout(context, attrs) {
    /** How a film fills a view of another shape: CROP fills it and cuts off the rest, INSIDE shows all of the film, STRETCH bends it */
    enum class Fit { CROP, INSIDE, STRETCH }

    /** What was measured since the film was set. For tests and a look at slow phones. */
    class Readings {
        /** The decoder in use. A name with "android" or "google" means that the processor does the work */
        var decoder = "none"; internal set
        /** From the start until the first picture */
        var firstPictureMs = 0L; internal set
        /** Pictures drawn, and pictures left out because they came too late */
        @Volatile var drawn = 0; internal set
        @Volatile var dropped = 0; internal set
        /** Clips that have begun */
        @Volatile var clips = 0; internal set
        /** The longest time between two pictures, waits in the timeline included */
        @Volatile var longestWaitMs = 0f; internal set
        /** The same in the half second after a clip has begun */
        @Volatile var longestWaitAtJoinMs = 0f; internal set
    }

    /** null takes the film away. A new film starts with its timeline "main". The picture of the old one stays until the first one of the new film is there */
    var film: GertieFilm?
        get() = held
        set(value) { if (held !== value) { asked = "main" to 0; put(value, "main") } }
    /** How the film fills the view */
    var fit = Fit.CROP
        set(value) { if (field == value) return; field = value; poster.place(); painter?.shape(texture.width, texture.height, value) }
    /** Set to false while something else covers the view. That it was scrolled away or the app went to the background it sees for itself */
    var isActive = true
        set(value) { if (field == value) return; field = value; update() }
    /** The timeline that is playing, or the last one that played */
    var timeline = "main"; private set
    /** A timeline begins, by [play] or by a "go" in the file */
    var onTimeline: ((String) -> Unit)? = null
    /** A clip begins, also when it repeats. For labels and for finding mistakes; for sounds and the like use [onCue] */
    var onClip: ((String) -> Unit)? = null
    /** A frame that the file has named is shown */
    var onCue: ((String) -> Unit)? = null
    /** A timeline has come to its end, and its last picture stays */
    var onEnd: ((String) -> Unit)? = null
    /** A film cannot be played on this phone. Its poster stays on the screen */
    var onError: ((Exception) -> Unit)? = null
    var readings = Readings(); private set

    private inner class Poster(c: Context) : ImageView(c) {
        init { scaleType = ScaleType.MATRIX }
        override fun onSizeChanged(w: Int, h: Int, ow: Int, oh: Int) { super.onSizeChanged(w, h, ow, oh); place() }
        var shown: Bitmap? = null; private set
        override fun setImageBitmap(b: Bitmap?) { shown = b; super.setImageBitmap(b); place() }
        fun place() { val d = drawable ?: return; val x = width / d.intrinsicWidth.toFloat(); val y = height / d.intrinsicHeight.toFloat(); val s = if (fit == Fit.INSIDE) minOf(x, y) else maxOf(x, y)
            imageMatrix = Matrix().apply { if (fit == Fit.STRETCH) setScale(x, y) else { setScale(s, s); postTranslate((width - d.intrinsicWidth * s) / 2, (height - d.intrinsicHeight * s) / 2) } } }
    }
    private val texture = TextureView(context).apply { isOpaque = false; surfaceTextureListener = Listener() }
    private val poster = Poster(context)
    private val main = Handler(Looper.getMainLooper()) // not View.post, which waits while the view is in no window
    private var painter: Painter? = null; private var player: ExoPlayer? = null; private var projector: Projector? = null
    private var held: GertieFilm? = null; private var reel: Reel? = null // where the film is. It outlives the player, so that the film can go on
    private var plainDecoder = false // the decoder of the phone gave up on this film, so the one that comes with Android takes over
    private var ended = false; private var resting = false; private var announced = false; private val told = HashSet<String>(); private var asked = "main" to 0
    private var wish: String? = null // asked for, and waits for the end of a clip
    private val leave = Runnable { release() }
    private val saver = object : BroadcastReceiver() { override fun onReceive(c: Context, i: Intent) { if (still() != resting) update() } }

    init { addView(texture, LayoutParams(-1, -1)); addView(poster, LayoutParams(-1, -1)); importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS }

    override fun onMeasure(w: Int, h: Int) {
        val p = film?.poster; val a = MeasureSpec.getMode(w) == MeasureSpec.EXACTLY; val b = MeasureSpec.getMode(h) == MeasureSpec.EXACTLY; if (p == null || a && b) return super.onMeasure(w, h)
        fun most(s: Int) = if (MeasureSpec.getMode(s) == MeasureSpec.UNSPECIFIED) Int.MAX_VALUE else MeasureSpec.getSize(s)
        val shape = p.width.toDouble() / p.height; val x: Double; val y: Double
        if (a) { x = most(w).toDouble(); y = minOf(x / shape, most(h).toDouble()) } else if (b) { y = most(h).toDouble(); x = minOf(y * shape, most(w).toDouble()) }
        else { val s = minOf(1.0, most(w) / (p.width * resources.displayMetrics.density / 3.0), most(h) / (p.height * resources.displayMetrics.density / 3.0)); x = p.width * resources.displayMetrics.density / 3.0 * s; y = x / shape }
        fun exactly(v: Double) = MeasureSpec.makeMeasureSpec(Math.round(v).toInt(), MeasureSpec.EXACTLY)
        super.onMeasure(exactly(x), exactly(y))
    }
    override fun onVisibilityAggregated(on: Boolean) { super.onVisibilityAggregated(on); update() }
    override fun onLayout(changed: Boolean, l: Int, t: Int, r: Int, b: Int) { super.onLayout(changed, l, t, r, b); if (near() != close) main.post(eye) }
    override fun onWindowFocusChanged(on: Boolean) { super.onWindowFocusChanged(on); if (on && still() != resting) update() } // animations may have been switched off in the meantime
    override fun onAttachedToWindow() { super.onAttachedToWindow(); context.registerReceiver(saver, IntentFilter(PowerManager.ACTION_POWER_SAVE_MODE_CHANGED)) }
    override fun onDetachedFromWindow() { context.unregisterReceiver(saver); super.onDetachedFromWindow(); main.removeCallbacks(eye); hush(); resting = false; if (painter != null) release() } // what the app has not heard yet it hears when the view is back

    /**
     * Another timeline of the film. It begins when the clip that is playing has ended, or at once with [now]. A wait is cut short.
     * False when there is no film, or none of its timelines has this name. While the view is not visible nothing plays, so [onEnd] comes after it is seen again.
     */
    @JvmOverloads fun play(name: String = "main", now: Boolean = false): Boolean {
        val f = film ?: return false; if (name !in f.plan.timelines) return false
        val p = player; val r = reel; val still = still()
        if (r == null || still || p == null && ended) { reel = null; wish = null; if (still) release(); begins(name); cover(); if (still) rest(name, telling || SystemClock.uptimeMillis() - toldAt < 100) else update(); return true }
        ended = false; wish = name; cover(name); if (p == null) { r.go(name, 0, now); update(); return true } // the decoder was given back, and the clip goes on with the next one
        val over = p.playbackState == Player.STATE_ENDED
        val begin = r.go(name, if (over) shownAt + (System.nanoTime() - shownNs) / 1000 else p.currentPosition * 1000, now)
        if (over) after(begin) { again(begin) } else projector?.let { p.createMessage(it).setType(Renderer.MSG_CUSTOM_BASE).send() } // it may be asleep until the next picture
        return true
    }

    /**
     * The same as setting [film] and calling [play], but it may be called as often as you like and only does something when a value is another one. Made for Compose:
     *
     *     AndroidView({ GertieView(it) }, Modifier.fillMaxWidth(), onRelease = { it.film = null }) { it.show(film, if (done) "success" else "main") }
     *
     * Change [replay] to play the same timeline once more. A new film starts with [timeline] at once, or with "main" if it has none of this name.
     */
    @JvmOverloads fun show(film: GertieFilm?, timeline: String = "main", replay: Int = 0, now: Boolean = false) {
        val before = asked; asked = timeline to replay; if (held !== film) put(film, timeline) else if (film != null && before != asked) play(timeline, now)
    }
    private fun put(f: GertieFilm?, name: String) {
        // what is on the screen now. Out of sight, as in a list that uses its cells again, it would only be a picture of something else
        val sight = held != null && isAttachedToWindow && isShown && windowVisibility == View.VISIBLE && near(); val last = stop(sight); val was = if (sight) last ?: poster.shown else gone
        reel = null; held = f; hush(); plainDecoder = false; resting = false; wish = null; readings = Readings(); begins(if (f != null && name in f.timelines) name else "main")
        fresh = f != null; old = if (f != null) was else null; gone = null; poster.setImageBitmap(old); cover()
        if (f == null && was != null) { gone = was; main.post { if (gone === was) gone = null } } // another film may follow in the same breath
        requestLayout(); update()
        if (f != null && old != null && poster.shown === old && painter == null && !resting) { val t = timeline; Thread { val b = runCatching { f.picture(f.plan.first(t)) }.getOrNull(); main.post { if (b != null && held === f && fresh && timeline == t) poster.setImageBitmap(b) } }.start() } // it does not play now, so the picture has to come another way
    }
    private var fresh = false; private var old: Bitmap? = null; private var gone: Bitmap? = null // nothing of this film was shown yet; what the film before it showed last; the same for a moment after there is none
    /** Until the first picture of a new film is ready: the same one from the file if it is there, or what was on the screen before */
    private fun cover(name: String = timeline) {
        val f = held ?: return; if (!fresh) return; val n = if (still()) f.plan.still(name) else f.plan.first(name)
        (if (n == f.plan.still()) f.poster else if (n == f.plan.first()) f.opening else old)?.let { poster.setImageBitmap(it) }
    }

    /** Gives the video decoder back at once, for example before the app plays a video of its own. The picture stays, and the film goes on from there at the next [play] or change of [isActive] or visibility. */
    fun release() { val last = stop(film != null); if (last != null) poster.setImageBitmap(last) }

    private fun stop(keep: Boolean = false): Bitmap? {
        main.removeCallbacks(leave); main.removeCallbacks(watch); waits?.let { main.removeCallbacks(it) }; waits = null; val p = player; player = null; projector = null; p?.release(); reel?.leave()
        val last = painter?.close(keep); painter = null; poster.alpha = 1f; texture.alpha = 0f; return last
    }

    private fun still() = Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f || context.getSystemService(PowerManager::class.java).isPowerSaveMode
    private val seen get() = isActive && isAttachedToWindow && isShown && windowVisibility == View.VISIBLE && near()

    /** On the screen or close to it. Lists and scrolling pages keep more in the window than can be seen */
    private fun near(): Boolean {
        if (width == 0 || height == 0) return false; val m = 100 * resources.displayMetrics.density; val r = RectF(-m, -m, width + m, height + m); var v: View = this
        while (true) {
            val up = v.parent as? View ?: return true; v.matrix.mapRect(r); r.offset((v.left - up.scrollX).toFloat(), (v.top - up.scrollY).toFloat())
            if (((up as? ViewGroup)?.clipChildren != false || up.parent !is View) && (up.width == 0 || up.height == 0 || !r.intersects(0f, 0f, up.width.toFloat(), up.height.toFloat()))) return false; v = up
        }
    }
    // nothing tells a view that it was scrolled, in Compose least of all, so it looks five times a second while that would change anything
    private var close = false; private val eye = Runnable { if (near() != close) update() else look() }
    private fun look() { main.removeCallbacks(eye); if (film != null && isActive && isAttachedToWindow && isShown && windowVisibility == View.VISIBLE && (painter != null || !ended && !resting)) main.postDelayed(eye, 200) }

    private fun begins(name: String) { timeline = name; ended = false; announced = false; told.clear(); if (name == wish) wish = null }
    private fun tell(e: Reel.Event) { if (e.off) return; e.timeline?.let { begins(it); announced = true; onTimeline?.invoke(it) }; e.clip?.let { readings.clips++; onClip?.invoke(it) }; e.cue?.let { told += it; onCue?.invoke(it) } }

    private var telling = false; private var toldAt = -1000L // Compose passes on what changed only after the callback has returned, so a moment later still counts
    private var news: Runnable? = null; private fun hush() { news?.let { main.removeCallbacks(it) }; news = null }
    /** Nothing moves: a still picture for the timeline, and the app hears at once what it might wait for. [slow]: it was asked for by what the app just heard. An app that plays on and on this way would never come to rest, so it hears the rest when the timeline would be over */
    private fun rest(name: String, slow: Boolean = false) {
        val f = film ?: return; resting = true
        fun set(b: Bitmap) { poster.setImageBitmap(b); fresh = false; old = null }
        if (name == "main") set(f.poster) else Thread { val b = runCatching { f.still(name) }.getOrNull(); main.post { if (b != null && film === f && timeline == name && resting) set(b) } }.start()
        val (cues, ends) = f.plan.onTheWay(name); val open = cues.filter { it !in told }; hush()
        lateinit var mine: Runnable
        fun on() = news === mine && film === f && resting
        fun say(g: () -> Unit) { telling = true; try { g() } finally { telling = false } }
        val more = { for (c in open) if (on() && told.add(c)) say { onCue?.invoke(c) }.also { toldAt = SystemClock.uptimeMillis() }; if (on() && ends && !ended) { ended = true; say { onEnd?.invoke(name) }.also { toldAt = SystemClock.uptimeMillis() } } }
        mine = Runnable { if (on() && !announced) { announced = true; say { onTimeline?.invoke(name) } }; if (!slow) more() else if (on()) { mine = Runnable { more() }; news = mine; main.postDelayed(mine, if (ends) (f.plan.lasts(name) * 1000).toLong().coerceIn(1000, 1_000_000_000_000) else 1000) } }
        news = mine; main.post(mine)
    }

    private fun update() { close = near(); turn(); look() }
    private fun turn() {
        val f = film ?: return; val on = seen
        if (still()) { if (painter != null) release(); wish?.let { reel = null; begins(it) }; if (on && !resting) rest(timeline); return }
        if (resting && on) resting = false
        main.removeCallbacks(leave)
        if (painter != null) { player?.let { if (on) it.play() else it.pause() }; if (on) { go(); alive() } else { halt(); main.postDelayed(leave, 5000) }; return } // decoders are few, so none is kept for long
        val to = texture.surfaceTexture; if (!on || to == null || ended) return // when it has ended, its last picture is there
        start(f, to)
    }

    // Some decoders neither go on nor complain when a picture is damaged. An app that waits for the end would wait for ever
    private var aliveNs = 0L; private val watch = Runnable { watch() }
    private fun alive() { aliveNs = System.nanoTime(); main.removeCallbacks(watch); main.postDelayed(watch, 2000) }
    private fun watch() {
        val p = player ?: return; val r = reel ?: return; if (!p.playWhenReady || p.playbackState == Player.STATE_ENDED) return
        if ((System.nanoTime() - aliveNs) / 1000 > r.stays() + 4_000_000) broken(GertieException("The video decoder stopped in the middle of the film without saying why. The file may be damaged.")) else main.postDelayed(watch, 2000)
    }
    private fun broken(e: Exception) { if (plainDecoder) fail(e) else { plainDecoder = true; release(); update() } }

    // the one thing that happens when the last picture has had its time. It waits while the film rests
    private var waits: Runnable? = null; private var due = 0L; private var left = 0L
    private var shownAt = 0L; private var shownNs = 0L // the last picture: its time in the film and on the clock
    private fun after(at: Long, f: () -> Unit) { waits?.let { main.removeCallbacks(it) }; waits = Runnable { waits = null; f() }; left = maxOf(0, (at - shownAt) / 1000 - (System.nanoTime() - shownNs) / 1_000_000); due = -1; if (player?.playWhenReady == true) go() }
    private fun go() { val w = waits ?: return; if (due >= 0) return; due = SystemClock.uptimeMillis() + left; main.postAtTime(w, due) }
    private fun halt() { val w = waits ?: return; if (due < 0) return; main.removeCallbacks(w); left = maxOf(0, due - SystemClock.uptimeMillis()); due = -1 }

    /** The player has come to the end of the film and another timeline was asked for, so it starts again there */
    private fun again(from: Long) { val r = reel ?: return; shownAt = from; shownNs = System.nanoTime(); val (at, before) = r.start(); before.forEach(::tell); if (reel === r) after(at) { player?.seekTo(at / 1000); alive() } }

    private fun start(f: GertieFilm, to: SurfaceTexture) {
        val began = SystemClock.elapsedRealtime(); val r = readings
        painter = Painter(to, texture.width, texture.height, fit, f, r, object : Painter.Teller {
            override fun open(p: Painter) { main.post { if (painter === p) try { feed(f, p, r) } catch (e: Exception) { fail(e) } } }
            override fun first(p: Painter) { main.post { if (painter === p) { r.firstPictureMs = SystemClock.elapsedRealtime() - began; texture.alpha = 1f; poster.alpha = 0f; if (fresh) { fresh = false; if (old != null) poster.setImageBitmap(f.opening); old = null } } } }
            override fun failed(p: Painter, e: Exception) { main.post { if (painter === p) fail(e) } }
        })
    }
    private fun fail(e: Exception) { stop(); fresh = false; old = null; film?.let { poster.setImageBitmap(it.poster) }; onError?.invoke(e) }

    private fun feed(f: GertieFilm, paint: Painter, r: Readings) {
        val film = reel ?: Reel(f.strip, f.plan, timeline).also { reel = it }; val on = seen
        // at first the video chip. If it cannot follow this film, Android's own decoder, which needs more of the processor but plays everything
        val decoders = MediaCodecSelector { type, secure, tunnel -> MediaCodecSelector.DEFAULT.getDecoderInfos(type, secure, tunnel).let { l -> if (plainDecoder) l.sortedBy { !it.softwareOnly } else l } }
        var eye: Projector? = null; shownAt = 0; shownNs = 0
        val p = ExoPlayer.Builder(context, { handler, video, _, _, _ -> arrayOf(Projector(MediaCodecVideoRenderer.Builder(context).setMediaCodecSelector(decoders).setEnableDecoderFallback(true).setEventHandler(handler).setEventListener(video).setMaxDroppedFramesToNotify(1).setEarlySchedulingThresholdUs(EARLY), film).also { eye = it }) }, MediaSource.Factory.UNSUPPORTED).build()
        player = p; projector = eye; val look = eye!!
        // just before a picture is shown, on the player's thread
        p.setVideoFrameMetadataListener { at, release, _, _ ->
            paint.newest = release
            val now = SystemClock.uptimeMillis(); val ns = System.nanoTime() + look.early * 1000; val events = film.show(look.us)
            if (events.any { it.first.clip != null } && r.clips > 0) paint.joined = SystemClock.elapsedRealtimeNanos()
            main.post { if (reel === film && player === p) { shownAt = at; shownNs = ns; aliveNs = ns } }
            for ((e, t) in events) main.postAtTime({ if (reel === film) tell(e) }, now + maxOf(0, (look.early + t - at) / 1000))
        }
        p.addListener(object : Player.Listener {
            override fun onPlaybackStateChanged(s: Int) {
                if (s != Player.STATE_ENDED || player !== p) return
                val (rest, until) = film.rest(); if (shownNs == 0L) shownNs = System.nanoTime(); rest.forEach(::tell)
                if (player === p) after(until) { if (film.starts) again(until) else { ended = true; onEnd?.invoke(timeline) } }
            }
            override fun onPlayerError(e: PlaybackException) { if (player !== p) return; if (e.errorCode in 4000..4999) broken(e) else fail(e) }
        })
        p.addAnalyticsListener(object : AnalyticsListener {
            override fun onVideoDecoderInitialized(t: AnalyticsListener.EventTime, name: String, at: Long, ms: Long) { r.decoder = name }
            override fun onDroppedVideoFrames(t: AnalyticsListener.EventTime, n: Int, ms: Long) { r.dropped += n }
        })
        p.setVideoSurface(paint.input); p.setMediaSource(FilmSource(f.strip, film, f.plan.fps), film.start().first.let { (it + 999) / 1000 }); p.prepare(); p.playWhenReady = on; alive()
    }

    private companion object { const val EARLY = 30_000L } // µs. The painter waits for the moment itself, so the decoder need not let go of pictures sooner

    private inner class Listener : TextureView.SurfaceTextureListener {
        override fun onSurfaceTextureAvailable(s: SurfaceTexture, w: Int, h: Int) = update()
        override fun onSurfaceTextureSizeChanged(s: SurfaceTexture, w: Int, h: Int) { painter?.shape(w, h, fit) }
        override fun onSurfaceTextureDestroyed(s: SurfaceTexture): Boolean { if (painter != null) release(); return true }
        override fun onSurfaceTextureUpdated(s: SurfaceTexture) {}
    }
}
