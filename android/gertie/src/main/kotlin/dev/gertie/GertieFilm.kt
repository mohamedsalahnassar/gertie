package dev.gertie

import android.graphics.Bitmap
import android.graphics.Color
import android.media.MediaMetadataRetriever
import java.io.File

/** A film that was opened and found good: its tag was understood and a picture came out of it. */
class GertieFilm private constructor(
    val file: File,
    /** null: a plain video. It repeats from end to end, without transparency */
    val tag: GertieTag?,
    /** The first picture of the loop, with its transparency. Shown before the film is ready, and in its place when nothing should move */
    val poster: Bitmap,
    /** The colour of text that can be read on the upper half of the film */
    val ink: GertieTag.Ink,
    /** Size of the whole video, mask included */
    internal val width: Int, internal val height: Int,
) {
    companion object {
        /** Opens a file on this device. Takes a moment: not for the main thread. If this throws, keep whatever is on the screen. */
        @JvmStatic fun open(file: File): GertieFilm {
            val tag = GertieTag.read(file); val r = MediaMetadataRetriever()
            val frame = try {
                r.setDataSource(file.path); fun number(k: Int) = r.extractMetadata(k)?.toIntOrNull() ?: throw GertieException("no picture in the file")
                tag?.check(number(MediaMetadataRetriever.METADATA_KEY_DURATION) * 1000L, number(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH), number(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT))
                val loop = tag?.loop; val at = when { tag == null -> 0L; loop != null -> tag.us(loop.first); else -> tag.us(tag.intro!!.last) }
                r.getFrameAtTime(at, if (tag != null && loop == null) MediaMetadataRetriever.OPTION_CLOSEST else MediaMetadataRetriever.OPTION_CLOSEST_SYNC) ?: throw GertieException("no picture in the file")
            } catch (e: GertieException) { throw e } catch (e: Exception) { throw GertieException("the file cannot be played") } finally { r.release() }
            val poster = flatten(frame, tag)
            return GertieFilm(file, tag, poster, tag?.ink ?: if (brightness(poster) > 140) GertieTag.Ink.DARK else GertieTag.Ink.LIGHT, frame.width, frame.height)
        }

        // the colours, as solid as the mask says
        private fun flatten(f: Bitmap, tag: GertieTag?): Bitmap {
            val c = tag?.color ?: GertieRect(0, 0, f.width, f.height); val m = tag?.mask ?: return if (tag?.color == null) f else Bitmap.createBitmap(f, c.x, c.y, c.width, c.height)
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
