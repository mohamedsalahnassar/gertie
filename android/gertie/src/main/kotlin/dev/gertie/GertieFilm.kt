package dev.gertie

import android.graphics.Bitmap
import android.graphics.Color
import android.media.MediaDataSource
import android.media.MediaMetadataRetriever
import java.io.File
import java.io.InputStream
import java.nio.ByteBuffer

/** A film that was opened and found good: its tag was understood and a picture came out of it. It can be shown in several views at once, and it holds no decoder. */
class GertieFilm private constructor(
    /** null: it did not come from a file */
    val file: File?,
    /** null: a plain video. It repeats from end to end, without transparency */
    val tag: GertieTag?,
    /** The picture that stands for the timeline "main", with its transparency. Shown when nothing should move, or when the film cannot be played */
    val poster: Bitmap,
    /** The picture with which "main" begins. Shown until the decoder is ready */
    internal val opening: Bitmap,
    /** The colour of text that can be read on the upper half of the film */
    val ink: GertieTag.Ink,
    internal val strip: Strip, internal val plan: GertieTag,
) {
    /** The names of what can be played */
    val timelines: Set<String> get() = plan.timelines.keys

    /** The picture that stands for a timeline when nothing should move. Throws when the film has none of this name. Takes a moment: not for the main thread. */
    @Throws(GertieException::class) fun still(timeline: String = "main"): Bitmap { if (timeline !in timelines) throw GertieException("The film has no timeline called \"$timeline\". It has ${timelines.sorted().joinToString()}."); return picture(plan.still(timeline)) }
    internal fun picture(frame: Int): Bitmap = pictures(strip, plan, frame).first()

    companion object {
        /** Opens a file on this device. Takes a moment: not for the main thread. If this throws, keep whatever is on the screen. */
        @JvmStatic @Throws(GertieException::class) fun open(file: File): GertieFilm = open(Strip(file), file)

        /** Opens a film that is part of the app: `open(context.assets.open("film.mp4"))` or `open(resources.openRawResource(R.raw.film))`. The stream is closed. Not for the main thread. */
        @JvmStatic @Throws(GertieException::class) fun open(stream: InputStream): GertieFilm = open(Strip(ByteBuffer.wrap(try { stream.use { it.readBytes() } } catch (e: Exception) { throw GertieException("The film cannot be read: ${e.message ?: e}.") })), null)

        /** Opens a film that is in memory already, for example from the network. The bytes are not copied. Not for the main thread. */
        @JvmStatic @Throws(GertieException::class) fun open(bytes: ByteArray): GertieFilm = open(Strip(ByteBuffer.wrap(bytes)), null)

        private fun open(strip: Strip, file: File?): GertieFilm {
            val tag = strip.tag(); val plan = tag ?: strip.plain(); plan.check(strip)
            val (poster, opening) = pictures(strip, plan, plan.still(), plan.first()).let { it[0] to it[1] }
            return GertieFilm(file, tag, poster, opening, tag?.ink ?: if (brightness(poster) > 140) GertieTag.Ink.DARK else GertieTag.Ink.LIGHT, strip, plan)
        }

        private fun pictures(strip: Strip, plan: GertieTag, vararg frames: Int): List<Bitmap> {
            val r = MediaMetadataRetriever(); val done = HashMap<Int, Bitmap>()
            try {
                r.setDataSource(Bytes(strip.d))
                return frames.map { n -> done.getOrPut(n) {
                    val f = r.getFrameAtTime((n * 1e6 / strip.rate).toLong(), if (strip.group(n) >= 0) MediaMetadataRetriever.OPTION_CLOSEST_SYNC else MediaMetadataRetriever.OPTION_CLOSEST) ?: throw GertieException("No picture could be taken from the film. The file is damaged, or this device cannot decode it.")
                    flatten(f, plan)
                } }
            } catch (e: GertieException) { throw e } catch (e: Exception) { throw GertieException("The film cannot be played: this device could not open the video.") } finally { r.release() }
        }
        private class Bytes(private val d: ByteBuffer) : MediaDataSource() {
            override fun getSize() = d.limit().toLong()
            override fun readAt(at: Long, to: ByteArray, offset: Int, n: Int): Int { val b = d.duplicate(); if (at < 0 || at >= b.limit()) return -1; b.position(at.toInt()); return minOf(n, b.remaining()).also { b.get(to, offset, it) } }
            override fun close() {}
        }

        // the colours, as solid as the mask says
        private fun flatten(f: Bitmap, tag: GertieTag): Bitmap {
            val c = tag.color ?: GertieRect(0, 0, f.width, f.height); val m = tag.mask ?: return if (tag.color == null) f else Bitmap.createBitmap(f, c.x, c.y, c.width, c.height)
            val px = IntArray(c.width * c.height); f.getPixels(px, 0, c.width, c.x, c.y, c.width, c.height)
            val mk = IntArray(m.width * m.height); f.getPixels(mk, 0, m.width, m.x, m.y, m.width, m.height)
            for (y in 0 until c.height) { val row = y * m.height / c.height * m.width
                for (x in 0 until c.width) { val i = y * c.width + x; px[i] = px[i] and 0xFFFFFF or (solid(mk[row + x * m.width / c.width] shr 8 and 255) shl 24) } }
            return Bitmap.createBitmap(px, c.width, c.height, Bitmap.Config.ARGB_8888)
        }
        // just under solid counts as solid, just over clear as clear: video numbers are not exact
        private fun solid(v: Int) = ((v / 255f - .01f) / .98f * 255).toInt().coerceIn(0, 255)
        private fun brightness(b: Bitmap): Double { val p = Bitmap.createScaledBitmap(Bitmap.createBitmap(b, 0, 0, b.width, maxOf(1, b.height / 2)), 1, 1, true).getPixel(0, 0); return (.299 * Color.red(p) + .587 * Color.green(p) + .114 * Color.blue(p)) * Color.alpha(p) / 255 }
    }
}
