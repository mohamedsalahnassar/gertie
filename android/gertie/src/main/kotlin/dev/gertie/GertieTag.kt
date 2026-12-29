package dev.gertie

import java.io.File
import java.io.IOException

/** The file cannot be played, its tag cannot be followed, or it is not the file that was announced. Keep what was on the screen. */
class GertieException(message: String) : IOException(message)

/** A part of the picture, in pixels. */
data class GertieRect(val x: Int, val y: Int, val width: Int, val height: Int)

/** One step of a timeline. */
internal sealed interface GertieStep {
    data class Play(val clip: String, val times: Times, val speed: Double) : GertieStep
    data class Repeat(val steps: List<GertieStep>, val times: Times) : GertieStep {
        /** Without end, and nothing happens in it but waiting: one wait that never ends */
        val waits: Boolean = times.endless && idle(steps)
        private fun idle(l: List<GertieStep>): Boolean = l.all { when (it) { is Hold -> true; is Repeat -> idle(it.steps); is Pick -> idle(it.steps); is Play, is Go -> false } }
    }
    /** One of these, by chance, and not the same twice in a row */
    data class Pick(val steps: List<GertieStep>, val id: Int) : GertieStep
    /** The last picture stays for so many seconds */
    data class Hold(val from: Double, val to: Double) : GertieStep
    /** On to another timeline */
    data class Go(val timeline: String) : GertieStep

    /** Between [from] and [to] times, by chance. FOREVER has Int.MAX_VALUE for both */
    data class Times(val from: Int, val to: Int) { val endless get() = from == Int.MAX_VALUE; companion object { val ONCE = Times(1, 1); val FOREVER = Times(Int.MAX_VALUE, Int.MAX_VALUE) } }
}

/**
 * What a film says about itself: named clips on a strip of frames, and timelines that say in which order they play.
 * It is one line of JSON in the "comment" of the mp4, described in skills/gertie/references/format.md:
 *
 *     {"gertie":2,"fps":30,"clips":{"hello":[0,60],"idle":[60,180]},"timelines":{"main":["hello",{"play":"idle","times":"forever"}]}}
 */
@ConsistentCopyVisibility
data class GertieTag internal constructor(
    val fps: Int,
    /** Names for parts of the strip */
    val clips: Map<String, IntRange>,
    /** What can be played. There is always one called "main", which starts by itself */
    internal val timelines: Map<String, List<GertieStep>>,
    /** Moments the app is told about: onCue is called when one of these frames is shown */
    val cues: Map<String, List<Int>>,
    /** Frames that stand for a timeline when nothing should move, where the file names them */
    internal val stills: Map<String, Int>,
    /** Where the colours are in the picture. null: all of it */
    val color: GertieRect?,
    /** Where the mask is, white for solid. null: the film has no transparency */
    val mask: GertieRect?,
    /** The colour of text that can be read on the film. null: the file does not say */
    val ink: Ink?,
) {
    enum class Ink { LIGHT, DARK }
    /** The names of what can be played */
    val names: Set<String> get() = timelines.keys

    /** The tag may only name frames and pixels that are there, and clips begin at a key frame and end before one, or at the end. */
    internal fun check(s: Strip) {
        for ((k, c) in clips.toSortedMap()) {
            if (c.last >= s.frames) throw GertieException("The tag of this film is wrong: clip $k ends at frame ${c.last + 1}, but the film has only ${s.frames} frames.")
            if (s.group(c.first) < 0 || c.last + 1 != s.frames && s.group(c.last + 1) < 0) throw GertieException("The tag of this film is wrong: clip $k has to begin at a key frame, and end before one or at the end of the film.")
        }
        (cues.values.flatten() + stills.values).firstOrNull { it >= s.frames }?.let { throw GertieException("The tag of this film is wrong: a cue or a still names frame $it, but the last one is ${s.frames - 1}.") }
        for (r in listOfNotNull(color, mask)) if (r.x + r.width > s.across || r.y + r.height > s.down) throw GertieException("The tag of this film is wrong: color or mask reaches beyond the picture, which is ${s.across} x ${s.down}.")
    }

    /** The frame that stands for a timeline when nothing should move: what the file says, or the beginning of its first endless loop, or its last frame. */
    internal fun still(timeline: String = "main"): Int {
        val seen = HashSet<String>(); var last: Int? = null
        fun stands() = last ?: clips.values.minOf { it.first }
        fun first(l: List<GertieStep>): Int? { for (s in l) when (s) { is GertieStep.Play -> return clips.getValue(s.clip).first; is GertieStep.Repeat -> { if (s.waits) return stands(); first(s.steps)?.let { return it } }; is GertieStep.Pick -> first(s.steps)?.let { return it }; else -> {} }; return null }
        fun walk(l: List<GertieStep>, name: String?): Int? {
            if (name != null) { if (!seen.add(name)) return null; stills[name]?.let { return it } }
            for (s in l) when (s) {
                is GertieStep.Play -> { val c = clips.getValue(s.clip); if (s.times.endless) return c.first; last = c.last }
                is GertieStep.Repeat -> { if (s.waits) return stands(); if (s.times.endless) first(s.steps)?.let { return it }; walk(s.steps, null)?.let { return it } }
                is GertieStep.Pick -> walk(s.steps.take(1), null)?.let { return it }
                is GertieStep.Go -> return walk(timelines.getValue(s.timeline), s.timeline)
                is GertieStep.Hold -> {}
            }
            return null
        }
        return walk(timelines[timeline] ?: emptyList(), timeline) ?: stands()
    }

    /** The frame with which a timeline begins. Where chance decides, the first of the choices */
    internal fun first(timeline: String = "main"): Int {
        val seen = HashSet<String>()
        val least = clips.values.minOf { it.first }
        fun walk(l: List<GertieStep>): Int? { for (s in l) when (s) { is GertieStep.Play -> return clips.getValue(s.clip).first; is GertieStep.Repeat -> { if (s.waits) return least; walk(s.steps)?.let { return it } }; is GertieStep.Pick -> walk(s.steps)?.let { return it }; is GertieStep.Go -> return if (seen.add(s.timeline)) walk(timelines.getValue(s.timeline)) else null; is GertieStep.Hold -> {} }; return null }
        return walk(timelines[timeline] ?: emptyList()) ?: least
    }

    /** The cues a timeline comes past, each once, in order, and whether it ends by itself. For when nothing moves but the app still waits for them. */
    internal fun onTheWay(timeline: String): Pair<List<String>, Boolean> {
        val seen = hashSetOf(timeline); val out = LinkedHashSet<String>()
        fun walk(l: List<GertieStep>): Boolean? { // null: goes on with the next step
            for (s in l) when (s) {
                is GertieStep.Play -> { val c = clips.getValue(s.clip); cues.flatMap { (k, v) -> v.filter { it in c }.map { it to k } }.sortedWith(compareBy({ it.first }, { it.second })).forEach { out += it.second }; if (s.times.endless) return false }
                is GertieStep.Repeat -> { walk(s.steps)?.let { return it }; if (s.times.endless) return false }
                is GertieStep.Pick -> walk(s.steps.take(1))?.let { return it }
                is GertieStep.Go -> return if (seen.add(s.timeline)) walk(timelines.getValue(s.timeline)) ?: true else false
                is GertieStep.Hold -> {}
            }
            return null
        }
        val ends = walk(timelines[timeline] ?: emptyList()) ?: true; return out.toList() to ends
    }

    /** How long a timeline takes at least, in seconds: the lower end of every range, and the first of every choice. Infinite when it does not end by itself */
    internal fun lasts(timeline: String): Double {
        val seen = hashSetOf(timeline); var over = false; val ever = Double.POSITIVE_INFINITY
        fun walk(l: List<GertieStep>): Double { var t = 0.0; for (s in l) { if (over) break; when (s) {
            is GertieStep.Play -> if (s.times.endless) { t = ever; over = true } else t += clips.getValue(s.clip).count() / (fps * s.speed) * s.times.from
            is GertieStep.Repeat -> { val one = walk(s.steps); if (over) t += one else if (s.times.endless) { t = ever; over = true } else t += one * s.times.from }
            is GertieStep.Pick -> t += walk(s.steps.take(1)); is GertieStep.Hold -> t += s.from
            is GertieStep.Go -> { t += if (seen.add(s.timeline)) walk(timelines.getValue(s.timeline)) else ever; over = true }
        } }; return t }
        return walk(timelines[timeline] ?: emptyList())
    }

    companion object {
        private const val LONG = "The tag of this film is longer than 64 KB."
        private val NAME = Regex("[A-Za-z][A-Za-z0-9_-]{0,63}")
        /**
         * Reads the tag of a file. Returns null for a plain video without one.
         * Throws [GertieException] if there is a tag that this version cannot follow, so that the app can keep what it was showing.
         */
        @JvmStatic @Throws(GertieException::class) fun read(file: File): GertieTag? = Strip(file).tag()

        /** The tag in the bytes of a comment. null when it is something else. What begins like a tag and is too long or damaged is an error, or a film would play as what it is not */
        internal fun read(comment: ByteArray): GertieTag? {
            val s = String(comment, 0, minOf(comment.size, 65_537), Charsets.ISO_8859_1); if (!s.trimStart(' ', '\t', '\r', '\n').startsWith("{") || "\"gertie\"" !in s) return null
            if (comment.size > 65_536) throw GertieException(LONG)
            return parse(try { comment.decodeToString(throwOnInvalidSequence = true) } catch (e: CharacterCodingException) { throw GertieException("The tag of this film is damaged: it is not UTF-8.") })
        }

        internal fun parse(json: String): GertieTag {
            if (json.length > 65_536 || json.toByteArray().size > 65_536) throw GertieException(LONG)
            val o = Json(json).read() as? Map<*, *> ?: throw GertieException("The tag of this film is damaged: it is not a JSON object.")
            fun bad(what: String): Nothing = throw GertieException("The tag of this film is wrong: $what.")
            fun whole(v: Any?, what: String, from: Int = 0, to: Int = 100_000_000) = (v as? Double)?.takeIf { it == Math.floor(it) && it >= from && it <= to }?.toInt() ?: bad("$what must be a whole number from $from to $to")
            fun span(v: Any?, what: String): IntRange { val a = (v as? List<*>)?.takeIf { it.size == 2 } ?: bad("$what must be two frames, [first, end]"); val f = whole(a[0], what); val t = whole(a[1], what); if (f >= t) bad("$what ends before it begins"); return f until t }
            fun rect(k: String): GertieRect? { val a = ((o[k] ?: return null) as? List<*>)?.takeIf { it.size == 4 } ?: bad("$k must be four numbers, [left, top, width, height]"); val n = a.mapIndexed { i, v -> whole(v, k, if (i > 1) 1 else 0, 8192) }; return GertieRect(n[0], n[1], n[2], n[3]) }
            val version = whole(o["gertie"], "gertie"); if (version != 1 && version != 2) throw GertieException("This film was made for a newer version of Gertie: its tag has the number $version, and this library knows 1 and 2.")
            val color = rect("color"); val mask = rect("mask")
            if (mask != null) { if (color == null) bad("there is a mask but no color, so nobody knows where the colours are"); if (mask.x < color.x + color.width && color.x < mask.x + mask.width && mask.y < color.y + color.height && color.y < mask.y + mask.height) bad("mask and color lie over each other") }
            val fps = whole(o["fps"], "fps", 1, 120); val ink = when (o["ink"]) { "light" -> Ink.LIGHT; "dark" -> Ink.DARK; else -> null }

            if (version == 1) { // an intro that plays once, and a loop
                val c = listOf("intro", "loop").filter { o[it] != null }.associateWith { span(o[it], it) }; if (c.isEmpty()) bad("it has neither an intro nor a loop")
                return GertieTag(fps, c, mapOf("main" to c.keys.map { GertieStep.Play(it, if (it == "loop") GertieStep.Times.FOREVER else GertieStep.Times.ONCE, 1.0) }), emptyMap(), emptyMap(), color, mask, ink)
            }

            fun map(k: String) = o[k]?.let { it as? Map<*, *> ?: bad("$k must be an object with names") }?.entries?.associate { (n, v) -> (n as String).also { if (!NAME.matches(it)) bad("the name \"${it.take(80)}\" in $k is not allowed. A name has a letter first, then letters, digits, - and _, 64 at most") } to v }
            val clips = (map("clips") ?: bad("it has no clips")).also { if (it.size !in 1..256) bad("it must have 1 to 256 clips") }.mapValues { (k, v) -> span(v, "clip $k") }
            val raw = map("timelines") ?: bad("it has no timelines"); if ("main" !in raw) bad("it has no timeline called main"); if (raw.size > 64) bad("it has more than 64 timelines")
            var n = 0; var id = 0
            fun times(v: Any?, or: GertieStep.Times, what: String): GertieStep.Times { if (v == null) return or; if (v == "forever") return GertieStep.Times.FOREVER; val a = v as? List<*> ?: listOf(v, v); if (a.size != 2) bad("$what must be a number, two numbers or \"forever\""); val f = whole(a[0], what, 1, 1_000_000); val t = whole(a[1], what, 1, 1_000_000); if (f > t) bad("$what must have the smaller number first"); return GertieStep.Times(f, t) }
            fun list(v: Any?, whose: String, deep: Int): List<GertieStep> {
                val a = v as? List<*> ?: bad("timeline $whose needs a list of steps"); if (a.isEmpty()) bad("timeline $whose has an empty list of steps"); if (deep > 8) bad("timeline $whose is nested more than 8 levels deep")
                return a.map { x ->
                    if (++n > 2000) bad("it has more than 2000 steps")
                    val s = (if (x is String) mapOf("play" to x) else x) as? Map<*, *> ?: bad("a step of timeline $whose must have exactly one of play, repeat, pick, hold and go"); val kind = listOf("play", "repeat", "pick", "hold", "go").filter { it in s.keys }.singleOrNull() ?: bad("a step of timeline $whose must have exactly one of play, repeat, pick, hold and go")
                    for ((k, on) in listOf("times" to listOf("play", "repeat"), "speed" to listOf("play"))) if (k in s.keys && (kind !in on || s[k] == null)) bad(if (kind in on) "$k in timeline $whose is null" else "$k in timeline $whose stands at a \"$kind\". It belongs to ${on.joinToString(" and ")} only")
                    when (kind) {
                        "play" -> { val c = (s["play"] as? String)?.takeIf { it in clips } ?: bad("timeline $whose plays a clip that is not there: ${s["play"].toString().take(80)}"); val sp = s["speed"]; val speed = if (sp == null) 1.0 else (sp as? Double)?.takeIf { it in 0.1..4.0 } ?: bad("speed in timeline $whose must be a number from 0.1 to 4"); GertieStep.Play(c, times(s["times"], GertieStep.Times.ONCE, "times in timeline $whose"), speed) }
                        "repeat" -> GertieStep.Repeat(list(s["repeat"], whose, deep + 1), times(s["times"], GertieStep.Times.FOREVER, "times in timeline $whose"))
                        "pick" -> { val l = list(s["pick"], whose, deep + 1); GertieStep.Pick(l, ++id) }
                        "hold" -> { val h = s["hold"] as? List<*> ?: listOf(s["hold"], s["hold"]); val f = h.getOrNull(0) as? Double; val t = h.getOrNull(1) as? Double; if (h.size != 2 || f == null || t == null || !(f >= 0 && f <= t && t <= 3600)) bad("hold in timeline $whose must be seconds from 0 to 3600, or two such numbers with the smaller one first"); GertieStep.Hold(f, t) }
                        else -> GertieStep.Go((s["go"] as? String)?.takeIf { it in raw } ?: bad("timeline $whose goes to one that is not there: ${s["go"].toString().take(80)}"))
                    }
                }
            }
            val timelines = raw.mapValues { (k, v) -> list(v, k, 1) }
            val cues = map("cues").orEmpty().also { if (it.size > 256) bad("it has more than 256 cues") }.mapValues { (k, v) -> (v as? List<*> ?: listOf(v)).also { if (it.size !in 1..256) bad("cue $k must have 1 to 256 frames") }.map { whole(it, "cue $k") } }
            val stills = map("stills").orEmpty().mapValues { (k, v) -> if (k !in raw) bad("there is a still for a timeline that is not there: $k"); whole(v, "still $k") }
            return GertieTag(fps, clips, timelines, cues, stills, color, mask, ink)
        }
    }
}

/** Follows a timeline, one clip after another. The players on iOS and in the browser do the same, and ios/Tests/GertieTests/Films/timelines.json holds all of them to it. */
internal class Playhead(private val tag: GertieTag, name: String = "main", private val random: () -> Double = Math::random) {
    /** [clip] is null for a wait of [seconds], infinite if it never ends. [first]: its timeline has just begun */
    class Run(val timeline: String, val clip: String?, val speed: Double, val seconds: Double, val first: Boolean)
    private class Level(val steps: List<GertieStep>, var left: Int = 1, val play: Boolean = false) { var i = 0 }
    var timeline = name; private set
    private val stack = ArrayList<Level>(); private val last = HashMap<Int, Int>(); private var fresh = true
    init { start(name) }

    fun start(name: String) { timeline = name; fresh = true; stack.clear(); stack += Level(tag.timelines[name] ?: emptyList()) }

    /** What comes next. null at the end */
    fun next(): Run? {
        fun count(t: GertieStep.Times) = if (t.from == t.to) t.from else t.from + minOf(t.to - t.from, Math.floor(random() * (t.to - t.from + 1)).toInt())
        repeat(1000) { // a timeline that never shows anything ends here
            val l = stack.lastOrNull() ?: return null
            if (l.i >= l.steps.size) { if (l.left != Int.MAX_VALUE) l.left--; if (l.left > 0) l.i = 0 else stack.removeAt(stack.size - 1); return@repeat }
            when (val s = l.steps[l.i++]) {
                is GertieStep.Play -> if (l.play) return Run(timeline, s.clip, s.speed, 0.0, fresh).also { fresh = false } else stack += Level(listOf(s), count(s.times), true)
                is GertieStep.Repeat -> if (s.waits) { stack.clear(); return Run(timeline, null, 1.0, Double.POSITIVE_INFINITY, fresh) } else stack += Level(s.steps, count(s.times))
                is GertieStep.Pick -> {
                    var k = 0; if (s.steps.size > 1) { val before = last[s.id]; val n = if (before == null) s.steps.size else s.steps.size - 1; k = minOf(n - 1, Math.floor(random() * n).toInt()); if (before != null && k >= before) k++ }
                    last[s.id] = k; stack += Level(listOf(s.steps[k]))
                }
                is GertieStep.Hold -> { val h = if (s.from == s.to) s.from else s.from + random() * (s.to - s.from); if (h > 0) return Run(timeline, null, 1.0, h, fresh).also { fresh = false } }
                is GertieStep.Go -> start(s.timeline)
            }
        }
        stack.clear(); return null
    }
}

/** Just enough JSON for one line of tag, as strict as the standard, so that the tag can be read and tested without Android. Numbers are Double, objects are Map, lists are List. */
internal class Json(private val s: String) {
    private companion object { val NUMBER = Regex("-?(0|[1-9][0-9]*)(\\.[0-9]+)?([eE][+-]?[0-9]+)?") }
    private var i = 0
    fun read(): Any? = try { value(0).also { space(); if (i != s.length) wrong() } } catch (e: IndexOutOfBoundsException) { wrong() }
    private fun wrong(): Nothing = throw GertieException("The tag of this film is damaged: it is not valid JSON near character ${minOf(i, s.length) + 1}.")
    private fun space() { while (i < s.length && s[i] in " \t\r\n") i++ }
    private fun next(c: Char): Boolean { space(); return if (s[i] == c) { i++; true } else false }
    private fun word(w: String, v: Any?): Any? = if (s.startsWith(w, i)) { i += w.length; v } else wrong()
    private fun value(deep: Int): Any? {
        if (deep > 24) wrong(); space()
        return when (s[i]) {
            '{' -> { i++; val m = HashMap<String, Any?>(); if (!next('}')) { while (true) { space(); if (s[i] != '"') wrong(); val k = text(); if (!next(':')) wrong(); m[k] = value(deep + 1); if (!next(',')) break }; if (!next('}')) wrong() }; m }
            '[' -> { i++; val l = ArrayList<Any?>(); if (!next(']')) { while (true) { l.add(value(deep + 1)); if (!next(',')) break }; if (!next(']')) wrong() }; l }
            '"' -> text(); 't' -> word("true", true); 'f' -> word("false", false); 'n' -> word("null", null)
            else -> { val a = i; while (i < s.length && s[i] in "+-.eE0123456789") i++; s.substring(a, i).takeIf { NUMBER.matches(it) }?.toDouble() ?: wrong() }
        }
    }
    private fun text(): String { i++; val b = StringBuilder(); while (s[i] != '"') { if (s[i] == '\\') { i++; b.append(when (s[i]) { 'n' -> '\n'; 't' -> '\t'; 'r' -> '\r'; 'b' -> '\b'; 'f' -> '\u000C'; '"', '\\', '/' -> s[i]; 'u' -> { val h = s.substring(i + 1, i + 5); if (!h.all { it in '0'..'9' || it in 'a'..'f' || it in 'A'..'F' }) wrong(); i += 4; h.toInt(16).toChar() }; else -> wrong() }) } else if (s[i] < ' ') wrong() else b.append(s[i]); i++ }; i++; return b.toString() }
}
