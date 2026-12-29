package dev.gertie

import android.content.Context
import android.graphics.Matrix
import android.graphics.SurfaceTexture
import android.net.Uri
import android.os.PowerManager
import android.os.SystemClock
import android.provider.Settings
import android.util.AttributeSet
import android.view.TextureView
import android.view.View
import android.widget.FrameLayout
import android.widget.ImageView
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.analytics.AnalyticsListener
import androidx.media3.exoplayer.mediacodec.MediaCodecSelector

/**
 * Shows a film the way its tag says. The app's own background is seen through wherever the film says so.
 * It rests by itself when it is off the window or not visible, when animations are switched off and in battery saver; with the last two the poster is shown.
 * With wrap_content it takes the shape of the film. In any other shape the film fills it and the rest is cut off.
 */
@androidx.annotation.OptIn(UnstableApi::class)
class GertieView @JvmOverloads constructor(context: Context, attrs: AttributeSet? = null) : FrameLayout(context, attrs) {
    /** What was measured since the film was set. For tests and a look at slow phones. */
    class Readings { var decoder = "none"; var firstPictureMs = 0L; @Volatile var drawn = 0; @Volatile var longestWaitMs = 0f; @Volatile var longestWaitAtJoinMs = 0f; @Volatile var rounds = 0; var dropped = 0 }

    /** null takes the film away */
    var film: GertieFilm? = null
        set(value) { if (field === value) return; release(); field = value; plainDecoder = false; readings = Readings(); poster.animate().cancel(); poster.setImageBitmap(value?.poster); poster.alpha = 1f; requestLayout(); update() }
    /** Set to false while something else covers the view, while it is scrolled away, and from onStop to onStart */
    var isActive = true
        set(value) { if (field == value) return; field = value; update() }
    /** Called on the main thread when a film cannot be played. Its poster stays on the screen */
    var onError: ((Exception) -> Unit)? = null
    var readings = Readings(); private set

    private val texture = TextureView(context).apply { isOpaque = false; surfaceTextureListener = Listener() }
    private val poster = object : ImageView(context) {
        override fun onSizeChanged(w: Int, h: Int, ow: Int, oh: Int) { super.onSizeChanged(w, h, ow, oh); fit() }
        override fun setImageBitmap(b: android.graphics.Bitmap?) { super.setImageBitmap(b); fit() }
        private fun fit() { val d = drawable ?: return; val s = maxOf(width / d.intrinsicWidth.toFloat(), height / d.intrinsicHeight.toFloat()); imageMatrix = Matrix().apply { setScale(s, s); postTranslate((width - d.intrinsicWidth * s) / 2, (height - d.intrinsicHeight * s) / 2) } }
    }.apply { scaleType = ImageView.ScaleType.MATRIX }
    private var player: ExoPlayer? = null
    private var painter: Painter? = null
    private var plainDecoder = false // the decoder of the phone gave up on this film, so the one that comes with Android takes over

    init { addView(texture, LayoutParams(-1, -1)); addView(poster, LayoutParams(-1, -1)); importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS }

    override fun onMeasure(w: Int, h: Int) {
        val p = film?.poster; if (p == null || MeasureSpec.getMode(h) == MeasureSpec.EXACTLY || MeasureSpec.getMode(w) == MeasureSpec.UNSPECIFIED) return super.onMeasure(w, h)
        val width = MeasureSpec.getSize(w); var height = (width.toLong() * p.height / p.width).toInt(); if (MeasureSpec.getMode(h) == MeasureSpec.AT_MOST) height = minOf(height, MeasureSpec.getSize(h))
        super.onMeasure(MeasureSpec.makeMeasureSpec(width, MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(height, MeasureSpec.EXACTLY))
    }
    override fun onVisibilityAggregated(on: Boolean) { super.onVisibilityAggregated(on); update() }

    /** Gives the video decoder back at once. The film starts again from its beginning at the next change of [isActive] or visibility. */
    fun release() { player?.release(); player = null; painter?.close(); painter = null; poster.animate().cancel(); poster.alpha = 1f; texture.alpha = 0f }

    private fun mayMove() = Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) > 0f && !context.getSystemService(PowerManager::class.java).isPowerSaveMode

    private fun update() {
        val f = film; if (f == null || !mayMove()) return release()
        val on = isActive && isAttachedToWindow && isShown && windowVisibility == View.VISIBLE
        val p = player; if (p != null) { if (on) p.play() else p.pause(); return }
        val to = texture.surfaceTexture; if (!on || to == null) return
        try { start(f, to) } catch (e: Exception) { release(); onError?.invoke(e) }
    }

    private fun start(f: GertieFilm, to: SurfaceTexture) {
        val began = SystemClock.elapsedRealtime(); val r = readings; val tag = f.tag; val uri = Uri.fromFile(f.file)
        val paint = Painter(to, texture.width, texture.height, f, r) { p -> post { if (painter === p) { r.firstPictureMs = SystemClock.elapsedRealtime() - began; texture.alpha = 1f; poster.animate().alpha(0f).setDuration(120).start() } } }
        painter = paint
        fun part(from: Int, to: Int) = MediaItem.Builder().setUri(uri).setClippingConfiguration(MediaItem.ClippingConfiguration.Builder().setStartPositionUs(tag!!.us(from)).setEndPositionUs(tag.us(to)).setStartsAtKeyFrame(true).build()).build()
        val intro = tag?.intro; val loop = tag?.loop
        // when the loop follows the intro in the file, the first round is played as one piece with it. Nothing has to be joined at the moment people watch most closely
        val parts = when { tag == null -> listOf(MediaItem.fromUri(uri)); loop == null -> listOf(part(intro!!.first, intro.last + 1)); intro == null -> listOf(part(loop.first, loop.last + 1))
            else -> listOf(part(intro.first, if (intro.last + 1 == loop.first) loop.last + 1 else intro.last + 1), part(loop.first, loop.last + 1)) }
        val repeats = tag == null || loop != null
        // at first the video chip. If it cannot follow this film, Android's own decoder, which needs more of the processor but plays everything
        val decoders = MediaCodecSelector { type, secure, tunnel -> MediaCodecSelector.DEFAULT.getDecoderInfos(type, secure, tunnel).let { l -> if (plainDecoder) l.sortedBy { !it.softwareOnly } else l } }
        player = ExoPlayer.Builder(context, DefaultRenderersFactory(context).setEnableDecoderFallback(true).setMediaCodecSelector(decoders)).build().apply {
            addListener(object : Player.Listener {
                // from the first round on, the loop repeats by itself. The player has the next round ready before this one ends
                override fun onMediaItemTransition(item: MediaItem?, reason: Int) { if (reason == Player.MEDIA_ITEM_TRANSITION_REASON_PLAYLIST_CHANGED) return; if (repeats && currentMediaItemIndex == parts.size - 1) repeatMode = Player.REPEAT_MODE_ONE; r.rounds++; painter?.joined = SystemClock.elapsedRealtimeNanos() }
                override fun onPlayerError(e: PlaybackException) { this@GertieView.release(); // the player's own release() would be meant otherwise
                    if (!plainDecoder && e.errorCode in 4000..4999) { plainDecoder = true; update() } else onError?.invoke(e) }
            })
            addAnalyticsListener(object : AnalyticsListener {
                override fun onVideoDecoderInitialized(t: AnalyticsListener.EventTime, name: String, at: Long, ms: Long) { r.decoder = name }
                override fun onDroppedVideoFrames(t: AnalyticsListener.EventTime, n: Int, ms: Long) { r.dropped += n }
            })
            trackSelectionParameters = trackSelectionParameters.buildUpon().setTrackTypeDisabled(C.TRACK_TYPE_AUDIO, true).build()
            volume = 0f; setVideoSurface(paint.input); setMediaItems(parts); if (repeats && parts.size == 1) repeatMode = Player.REPEAT_MODE_ONE; prepare(); playWhenReady = true
        }
    }

    private inner class Listener : TextureView.SurfaceTextureListener {
        override fun onSurfaceTextureAvailable(s: SurfaceTexture, w: Int, h: Int) = update()
        override fun onSurfaceTextureSizeChanged(s: SurfaceTexture, w: Int, h: Int) { painter?.resize(w, h) }
        override fun onSurfaceTextureDestroyed(s: SurfaceTexture): Boolean { release(); return true }
        override fun onSurfaceTextureUpdated(s: SurfaceTexture) {}
    }
}
