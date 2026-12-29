package dev.gertie

import android.media.MediaFormat
import android.os.SystemClock
import androidx.annotation.OptIn
import androidx.media3.common.Format
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.mediacodec.MediaCodecAdapter
import androidx.media3.exoplayer.video.MediaCodecVideoRenderer
import java.nio.ByteBuffer

/** Android's video renderer, which asks the [Reel] about each decoded picture: whether it is still wanted, and when. */
@OptIn(UnstableApi::class)
internal class Projector(how: Builder, private val reel: Reel) : MediaCodecVideoRenderer(how) {
    /** The picture that is about to be shown: its time on the tape, and how long until it is due */
    var us = 0L; private set
    var early = 0L; private set

    override fun processOutputBuffer(position: Long, elapsed: Long, codec: MediaCodecAdapter?, buffer: ByteBuffer?, index: Int, flags: Int, samples: Int, time: Long, leadIn: Boolean, last: Boolean, format: Format): Boolean {
        val zero = outputStreamOffsetUs; us = time - zero; val now = position - zero + SystemClock.elapsedRealtime() * 1000 - elapsed; val at = reel.place(us, now)
        if (at == Reel.SKIP) { skipOutputBuffer(codec!!, index, us); return true }
        early = at - now; return super.processOutputBuffer(position, elapsed, codec, buffer, index, flags, samples, at + zero, false, last, format)
    }
    // unless told not to, Android leaves out pictures when the painter is held up for a moment
    override fun getMediaFormat(f: Format, mime: String, most: CodecMaxValues, rate: Float, plain: Boolean, session: Int): MediaFormat = super.getMediaFormat(f, mime, most, rate, plain, session).apply { setInteger("allow-frame-drop", 0) }
    // frames may only follow each other as the reel hands them out
    override fun supportsResetPositionWithoutKeyFrameReset(position: Long) = false
}
