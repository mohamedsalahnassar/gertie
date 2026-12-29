package dev.gertie

import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.ColorInfo
import androidx.media3.common.Format
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.TrackGroup
import androidx.media3.common.util.ParsableByteArray
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.TransferListener
import androidx.media3.decoder.DecoderInputBuffer
import androidx.media3.exoplayer.FormatHolder
import androidx.media3.exoplayer.LoadingInfo
import androidx.media3.exoplayer.SeekParameters
import androidx.media3.exoplayer.source.BaseMediaSource
import androidx.media3.exoplayer.source.MediaPeriod
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.SampleStream
import androidx.media3.exoplayer.source.SinglePeriodTimeline
import androidx.media3.exoplayer.source.TrackGroupArray
import androidx.media3.exoplayer.trackselection.ExoTrackSelection
import androidx.media3.exoplayer.upstream.Allocator
import androidx.media3.extractor.AvcConfig
import androidx.media3.extractor.HevcConfig

/** Gives ExoPlayer the frames of a [Reel] as one film without an end. The player keeps what it is good at: decoders, their faults, and the right moment for each picture. */
@OptIn(UnstableApi::class)
internal class FilmSource(private val strip: Strip, private val reel: Reel, fps: Int) : BaseMediaSource() {
    private val item = MediaItem.Builder().setMediaId("gertie").build()
    private val format: Format = Format.Builder().setWidth(strip.width).setHeight(strip.height).setRotationDegrees(strip.turned).setFrameRate(fps.toFloat()).setMaxInputSize(strip.room).apply {
        val p = ParsableByteArray(strip.conf)
        try {
            if (strip.hevc) HevcConfig.parse(p).let { setSampleMimeType(MimeTypes.VIDEO_H265); setInitializationData(it.initializationData); setCodecs(it.codecs); setMaxNumReorderSamples(it.maxNumReorderPics); colors(it.colorSpace, it.colorRange, it.colorTransfer) }
            else AvcConfig.parse(p).let { setSampleMimeType(MimeTypes.VIDEO_H264); setInitializationData(it.initializationData); setCodecs(it.codecs); setMaxNumReorderSamples(it.maxNumReorderFrames); colors(it.colorSpace, it.colorRange, it.colorTransfer) }
        } catch (e: Exception) { throw GertieException("The film cannot be played: the description of its H.264 or H.265 video is damaged.") }
    }.build()

    private fun Format.Builder.colors(space: Int, range: Int, transfer: Int) = setColorInfo(ColorInfo.Builder().setColorSpace(space).setColorRange(range).setColorTransfer(transfer).build())

    override fun getMediaItem() = item
    override fun maybeThrowSourceInfoRefreshError() {}
    override fun prepareSourceInternal(l: TransferListener?) = refreshSourceInfo(SinglePeriodTimeline(C.TIME_UNSET, true, false, false, null, item))
    override fun releaseSourceInternal() {}
    override fun createPeriod(id: MediaSource.MediaPeriodId, a: Allocator, start: Long): MediaPeriod = Period()
    override fun releasePeriod(p: MediaPeriod) {}

    private inner class Period : MediaPeriod, SampleStream {
        private var told = false; private var waiting: Reel.Sample? = null
        override fun prepare(c: MediaPeriod.Callback, at: Long) = c.onPrepared(this)
        override fun maybeThrowPrepareError() {}
        override fun getTrackGroups() = TrackGroupArray(TrackGroup(format))
        override fun selectTracks(want: Array<ExoTrackSelection?>, keep: BooleanArray, streams: Array<SampleStream?>, reset: BooleanArray, at: Long): Long {
            for (i in want.indices) { if (streams[i] != null && (want[i] == null || !keep[i])) streams[i] = null; if (streams[i] == null && want[i] != null) { streams[i] = this; reset[i] = true; told = false } }
            return seekToUs(at)
        }
        override fun discardBuffer(at: Long, key: Boolean) {}
        override fun readDiscontinuity() = C.TIME_UNSET
        override fun seekToUs(at: Long): Long { waiting = null; reel.seek(at); return at }
        override fun getAdjustedSeekPositionUs(at: Long, p: SeekParameters) = at
        override fun getBufferedPositionUs() = C.TIME_END_OF_SOURCE
        override fun getNextLoadPositionUs() = C.TIME_END_OF_SOURCE
        override fun continueLoading(i: LoadingInfo) = false
        override fun isLoading() = false
        override fun reevaluateBuffer(at: Long) {}

        override fun isReady() = true
        override fun maybeThrowError() {}
        override fun skipData(at: Long) = 0
        override fun readData(h: FormatHolder, b: DecoderInputBuffer, flags: Int): Int {
            if (!told || flags and SampleStream.FLAG_REQUIRE_FORMAT != 0) { h.format = format; told = true; return C.RESULT_FORMAT_READ }
            val s = waiting ?: reel.next(); if (s == null) { b.addFlag(C.BUFFER_FLAG_END_OF_STREAM); return C.RESULT_BUFFER_READ }
            b.timeUs = s.us; if (strip.key(s.i)) b.addFlag(C.BUFFER_FLAG_KEY_FRAME)
            if (flags and SampleStream.FLAG_OMIT_SAMPLE_DATA == 0) { b.ensureSpaceForWrite(strip.room); strip.copy(s.i, b.data!!) }
            waiting = if (flags and SampleStream.FLAG_PEEK != 0) s else null
            return C.RESULT_BUFFER_READ
        }
    }
}
