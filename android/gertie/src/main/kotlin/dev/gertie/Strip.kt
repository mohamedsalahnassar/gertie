package dev.gertie

import java.io.File
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.nio.channels.FileChannel

/**
 * The strip of frames in an mp4: where each one lies in the file, and which groups can be decoded on their own.
 * Read directly, because playing clips in any order needs the frames themselves and not a player that owns the file. Every number is checked, since films come from outside.
 */
internal class Strip(internal val d: ByteBuffer) {
    constructor(file: File) : this(try { RandomAccessFile(file, "r").use { f ->
        // films are small, so they are kept in memory and nothing that happens to the file later can do harm. Only a large video stays where it is
        val n = f.length(); if (n > 32_000_000) f.channel.map(FileChannel.MapMode.READ_ONLY, 0, n) else ByteBuffer.allocateDirect(n.toInt()).also { b -> while (b.hasRemaining() && f.channel.read(b) > 0) { }; b.flip() }
    } } catch (e: Exception) { throw GertieException("The film cannot be read: ${e.message ?: e}.") })

    /** Frames that need nothing from outside, a key frame and what leans on it: [first] until [end] */
    class Group(val first: Int, val end: Int)
    private class Box(val name: String, val from: Int, val to: Int) { val size get() = to - from }

    val width: Int; val height: Int; val frames: Int; val hevc: Boolean
    /** Phones film lying down and note how far the picture has to be turned: 0, 90, 180 or 270 degrees */
    val turned: Int
    /** The size as shown */
    val across get() = if (turned % 180 == 0) width else height
    val down get() = if (turned % 180 == 0) height else width
    /** Frames a second, on average. For videos without a tag */
    val rate: Double
    /** The contents of avcC or hvcC: what a decoder has to know first */
    val conf: ByteArray
    // in the order of decoding; index is the place when shown
    val at: IntArray; val size: IntArray; val index: IntArray
    val groups: List<Group>; val largest: Int
    private val comment: ByteArray?

    init {
        try {
            val end = d.limit()
            fun fail(): Nothing = throw GertieException("This is not an mp4 with H.264 or H.265 video, or it is damaged or incomplete.")
            fun u32(i: Int) = d.getInt(i).toLong() and 0xFFFFFFFFL
            fun u16(i: Int) = d.getShort(i).toInt() and 0xFFFF
            fun count(i: Int) = u32(i).let { if (it > 200_000) fail() else it.toInt() }
            fun boxes(b: Box, skip: Int = 0): List<Box> {
                val out = ArrayList<Box>(); var p = b.from + skip
                while (p + 8 <= b.to) {
                    var n = u32(p); val name = String(CharArray(4) { (d.get(p + 4 + it).toInt() and 255).toChar() }); var head = 8
                    if (n == 1L) { if (p + 16 > b.to) break; n = d.getLong(p + 8); head = 16 } else if (n == 0L) n = (b.to - p).toLong()
                    if (n < head || n > b.to - p) break; out += Box(name, p + head, p + n.toInt()); p += n.toInt()
                }
                return out
            }
            fun box(b: Box?, vararg path: String): Box? = path.fold(b) { x, n -> x?.let { boxes(it).firstOrNull { y -> y.name == n } } }
            val moov = box(Box("", 0, end), "moov") ?: fail()

            // moov / udta / meta / ilst / ©cmt / data
            val meta = box(moov, "udta", "meta"); val list = meta?.let { m -> boxes(m, 4).firstOrNull { it.name == "ilst" } ?: box(m, "ilst") }; val c = box(list, "\u00A9cmt", "data")
            comment = c?.takeIf { it.size > 8 }?.let { b -> ByteArray(minOf(b.size - 8, 65_537)) { d.get(b.from + 8 + it) } }

            val trak = boxes(moov).firstOrNull { t -> t.name == "trak" && box(t, "mdia", "hdlr")?.let { u32(it.from + 8) } == 0x76696465L } ?: fail(); val mdia = box(trak, "mdia") // "vide"
            turned = box(trak, "tkhd")?.takeIf { it.size >= 84 }?.let { b -> val m = b.from + if (d.get(b.from).toInt() == 1) 52 else 40; val x = d.getInt(m); val y = d.getInt(m + 4); if (y > 0 && x == 0) 90 else if (y < 0 && x == 0) 270 else if (x < 0 && y == 0) 180 else 0 } ?: 0
            val stbl = box(mdia, "minf", "stbl") ?: fail(); val mdhd = box(mdia, "mdhd") ?: fail(); val entry = box(stbl, "stsd")?.let { boxes(it, 8).firstOrNull() } ?: fail()
            val stsz = box(stbl, "stsz") ?: fail(); val stsc = box(stbl, "stsc") ?: fail(); val stts = box(stbl, "stts") ?: fail()
            val scale = u32(mdhd.from + if (d.get(mdhd.from).toInt() == 1) 20 else 12); if (scale <= 0) fail()
            hevc = when (entry.name) { "avc1", "avc3" -> false; "hvc1", "hev1" -> true; else -> fail() }
            width = u16(entry.from + 24); height = u16(entry.from + 26); if (width !in 1..8192 || height !in 1..8192) fail()
            conf = boxes(entry, 78).firstOrNull { it.name == if (hevc) "hvcC" else "avcC" }?.takeIf { it.size in 7..65_536 }?.let { b -> ByteArray(b.size) { d.get(b.from + it) } } ?: fail()

            // sizes, places and times
            val same = u32(stsz.from + 4); val n = count(stsz.from + 8); if (n < 1 || same == 0L && stsz.size < 12 + 4L * n) fail()
            size = IntArray(n) { i -> (if (same > 0) same else u32(stsz.from + 12 + 4 * i)).let { if (it < 1 || it > end) fail() else it.toInt() } }
            val wide = box(stbl, "co64"); val chunks = wide ?: box(stbl, "stco") ?: fail(); val m = count(chunks.from + 4); if (m < 1 || chunks.size < 8 + (if (wide == null) 4L else 8L) * m) fail()
            val runs = count(stsc.from + 4); if (runs < 1 || stsc.size < 8 + 12L * runs) fail()
            at = IntArray(n); var k = 0
            for (r in 0 until runs) {
                val from = u32(stsc.from + 8 + 12 * r); val per = u32(stsc.from + 12 + 12 * r); val to = if (r + 1 < runs) u32(stsc.from + 20 + 12 * r) else m + 1L; if (from < 1 || to <= from || to > m + 1 || per < 1) fail()
                for (x in from until to) { var p = if (wide == null) u32(chunks.from + 4 + 4 * x.toInt()) else d.getLong(chunks.from + 8 * x.toInt()); repeat(minOf(per, (n - k).toLong()).toInt()) { if (p < 0 || p > end - size[k]) fail(); at[k] = p.toInt(); p += size[k++] } }
            }
            if (k != n) fail()
            val time = LongArray(n); var t = 0L; k = 0
            for (i in 0 until minOf(count(stts.from + 4), stts.size / 8)) { val v = u32(stts.from + 12 + 8 * i); repeat(minOf(u32(stts.from + 8 + 8 * i), (n - k).toLong()).toInt()) { time[k++] = t; t += v } }
            if (k != n || t <= 0) fail(); rate = n.toDouble() * scale / t
            box(stbl, "ctts")?.let { b -> var i = 0; for (e in 0 until minOf(count(b.from + 4), b.size / 8)) { val v = d.getInt(b.from + 12 + 8 * e); repeat(minOf(u32(b.from + 8 + 8 * e), (n - i).toLong()).toInt()) { time[i++] += v.toLong() } } }
            val keys = box(stbl, "stss")?.let { b -> IntArray(minOf(count(b.from + 4), n)) { count(b.from + 8 + 4 * it) - 1 } } ?: IntArray(n) { it }
            if (keys.isEmpty() || keys[0] != 0 || (1 until keys.size).any { keys[it] <= keys[it - 1] } || keys.last() >= n) fail()

            // a frame is known by its place in the order of showing. Times in the file may start anywhere
            index = IntArray(n); (0 until n).sortedWith(compareBy({ time[it] }, { it })).forEachIndexed { i, s -> index[s] = i }; if (index[0] != 0) fail()
            // key frames whose followers are all shown after everything before them. Others cannot be jumped to
            val g = ArrayList<Group>(); var from = 0; var highest = -1; var next = 1
            for (i in 0 until n) { if (next < keys.size && keys[next] == i) { next++; if (highest == i - 1 && index[i] == i) { g += Group(from, i); from = i } }; highest = maxOf(highest, index[i]) }
            g += Group(from, n); groups = g; frames = n; largest = size.max()
        } catch (e: IndexOutOfBoundsException) { throw GertieException("This is not an mp4 with H.264 or H.265 video, or it is damaged or incomplete.") }
    }

    /** Which group begins at this frame. Below 0: none */
    fun group(frame: Int) = groups.binarySearch { it.first.compareTo(frame) }

    /** Whether a frame, in the order of decoding, is the beginning of a group */
    fun key(i: Int) = group(i) >= 0

    /** null: a plain video */
    fun tag(): GertieTag? = comment?.let { GertieTag.read(it) }
    /** How a video without a tag plays: all of it, again and again */
    fun plain() = GertieTag.parse("{\"gertie\":1,\"fps\":${Math.round(rate).coerceIn(1, 120)},\"loop\":[0,$frames]}")

    /** Copies a frame the way decoders want it: every unit after 0 0 0 1 instead of after its length */
    fun copy(i: Int, to: ByteBuffer) {
        val b = d.duplicate(); b.limit(at[i] + size[i]); b.position(at[i]); val n = (if (hevc) conf.getOrElse(21) { 3 } else conf[4]).toInt() and 3
        while (b.remaining() > n) { var l = 0; repeat(n + 1) { l = l shl 8 or (b.get().toInt() and 255) }; if (l < 0 || l > b.remaining()) return; to.put(0).put(0).put(0).put(1); val end = b.limit(); b.limit(b.position() + l); to.put(b); b.limit(end) }
    }
    /** The most a copied frame can need: lengths of fewer than 4 bytes grow to 4 */
    val room get() = largest * 2 + 16
}
