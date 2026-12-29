package dev.gertie

import java.io.File
import java.io.IOException
import java.io.RandomAccessFile

/** The file cannot be played, its tag cannot be followed, or it is not the file that was announced. Keep what was on the screen. */
class GertieException(message: String) : IOException(message)

/** A part of the picture, in pixels. */
data class GertieRect(val x: Int, val y: Int, val width: Int, val height: Int)

/**
 * What a film says about itself. It is one line of JSON in the "comment" of the mp4, described in skills/gertie/references/format.md:
 *
 *     {"gertie":1,"fps":30,"intro":[0,150],"loop":[150,870],"color":[0,0,1170,600],"mask":[0,608,1170,300],"ink":"light"}
 *
 * Frames 0 to 149 play once, then 150 to 869 again and again. The end of a range is not part of it.
 */
data class GertieTag(
    val fps: Int,
    /** Plays once. null: the loop starts at once */
    val intro: IntRange?,
    /** Repeats until the film is taken away. null: the last picture of the intro stays */
    val loop: IntRange?,
    /** Where the colours are in the picture. null: all of it */
    val color: GertieRect?,
    /** Where the mask is, white for solid. null: the film has no transparency */
    val mask: GertieRect?,
    /** The colour of text that can be read on the film. null: the file does not say */
    val ink: Ink?,
) {
    enum class Ink { LIGHT, DARK }

    internal fun us(frame: Int) = frame * 1_000_000L / fps

    /** The tag may only name frames and pixels that are there. */
    internal fun check(lengthUs: Long, width: Int, height: Int) {
        for (r in listOfNotNull(intro, loop)) if (us(r.last + 1) > lengthUs + 500_000 / fps) throw GertieException("the tag names frames that are not there")
        for (r in listOfNotNull(color, mask)) if (r.x + r.width > width || r.y + r.height > height) throw GertieException("the tag names pixels that are not there")
    }

    companion object {
        /**
         * Reads the tag of a file. Returns null for a plain video without one.
         * Throws [GertieException] if there is a tag that this version cannot follow, so that the app can keep what it was showing.
         */
        @JvmStatic fun read(file: File): GertieTag? = comment(file)?.takeIf { "\"gertie\"" in it }?.let { parse(it) }

        @JvmStatic fun parse(json: String): GertieTag {
            val o = Json(json).read() as? Map<*, *> ?: throw GertieException("the tag is not readable")
            fun bad(what: String): Nothing = throw GertieException("the tag is wrong: $what")
            fun whole(v: Any?, what: String) = (v as? Double)?.takeIf { it == Math.floor(it) && it in 0.0..1e8 }?.toInt() ?: bad(what)
            whole(o["gertie"], "gertie").let { if (it != 1) throw GertieException("the film was made for a newer version ($it)") }
            val fps = whole(o["fps"], "fps").also { if (it !in 1..120) bad("fps") }
            fun span(k: String): IntRange? { val a = (o[k] ?: return null) as? List<*> ?: bad(k); if (a.size != 2) bad(k); val from = whole(a[0], k); val to = whole(a[1], k); if (from >= to) bad(k); return from until to }
            fun rect(k: String): GertieRect? { val a = (o[k] ?: return null) as? List<*> ?: bad(k); if (a.size != 4) bad(k); val n = a.map { whole(it, k) }; if (n.any { it > 8192 } || n[2] < 1 || n[3] < 1) bad(k); return GertieRect(n[0], n[1], n[2], n[3]) }
            val intro = span("intro"); val loop = span("loop"); if (intro == null && loop == null) bad("neither intro nor loop")
            return GertieTag(fps, intro, loop, rect("color"), rect("mask"), when (o["ink"]) { "light" -> Ink.LIGHT; "dark" -> Ink.DARK; else -> null })
        }

        // An mp4 is boxes inside boxes: size, name, content. Android hands out title and artist but not the comment, so it is looked up here:
        // moov / udta / meta / ilst / ©cmt / data
        private fun comment(file: File): String? = try {
            RandomAccessFile(file, "r").use { f ->
                class Box(val from: Long, val to: Long)
                fun Box.inside(name: String, skip: Int = 0): Box? {
                    var at = from + skip; val want = name.fold(0) { a, c -> a shl 8 or (c.code and 255) }
                    while (at + 8 <= to) {
                        f.seek(at); var size = f.readInt().toLong() and 0xFFFFFFFFL; val n = f.readInt(); var head = 8L
                        if (size == 1L) { size = f.readLong(); head = 16 } else if (size == 0L) size = to - at
                        if (size < head || size > to - at) return null
                        if (n == want) return Box(at + head, at + size)
                        at += size
                    }
                    return null
                }
                val meta = Box(0, f.length()).inside("moov")?.inside("udta")?.inside("meta") ?: return null
                val data = (meta.inside("ilst", 4) ?: meta.inside("ilst"))?.inside("\u00A9cmt")?.inside("data") ?: return null
                val size = data.to - data.from - 8; if (size !in 1..65_536) return null
                f.seek(data.from + 8); ByteArray(size.toInt()).also { f.readFully(it) }.decodeToString()
            }
        } catch (e: java.io.EOFException) { null }
    }
}

/** Just enough JSON for one line of tag, so that the tag can be read and tested without Android. Numbers are Double, objects are Map, lists are List. */
private class Json(private val s: String) {
    private var i = 0
    fun read(): Any? = try { value(0).also { space(); if (i != s.length) wrong() } } catch (e: IndexOutOfBoundsException) { wrong() }
    private fun wrong(): Nothing = throw GertieException("the tag is not readable")
    private fun space() { while (i < s.length && s[i] in " \t\r\n") i++ }
    private fun next(c: Char): Boolean { space(); return if (s[i] == c) { i++; true } else false }
    private fun word(w: String, v: Any?): Any? = if (s.startsWith(w, i)) { i += w.length; v } else wrong()
    private fun value(deep: Int): Any? {
        if (deep > 8) wrong(); space()
        return when (s[i]) {
            '{' -> { i++; val m = HashMap<String, Any?>(); if (!next('}')) { while (true) { space(); if (s[i] != '"') wrong(); val k = text(); if (!next(':')) wrong(); m[k] = value(deep + 1); if (!next(',')) break }; if (!next('}')) wrong() }; m }
            '[' -> { i++; val l = ArrayList<Any?>(); if (!next(']')) { while (true) { l.add(value(deep + 1)); if (!next(',')) break }; if (!next(']')) wrong() }; l }
            '"' -> text(); 't' -> word("true", true); 'f' -> word("false", false); 'n' -> word("null", null)
            else -> { val a = i; while (i < s.length && s[i] in "+-.eE0123456789") i++; s.substring(a, i).toDoubleOrNull() ?: wrong() }
        }
    }
    private fun text(): String { i++; val b = StringBuilder(); while (s[i] != '"') { if (s[i] == '\\') { i++; b.append(when (s[i]) { 'n' -> '\n'; 't' -> '\t'; 'r' -> '\r'; 'b' -> '\b'; 'f' -> '\u000C'; 'u' -> { val c = s.substring(i + 1, i + 5).toIntOrNull(16) ?: wrong(); i += 4; c.toChar() }; else -> s[i] }) } else b.append(s[i]); i++ }; i++; return b.toString() }
}
