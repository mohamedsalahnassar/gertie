package dev.gertie

/**
 * Turns a timeline into frames with their times, one after another, without end if the timeline has none.
 * Clips may follow each other in any order: each begins with a key frame, so the decoder goes from one to the next as if they were one film.
 *
 * There are two clocks. On the *tape* every frame that is handed to the decoder has a time of its own, later than all before it. *Shown* is the time at which the player shows it.
 * When a timeline is called off while the decoder already has frames of it, these stay on the tape as a gap, are left out when they come back, and the next clip follows them:
 * the decoder never has to be emptied, and a called-off frame can always be told from a wanted one.
 * The player's thread takes frames, the main thread changes the timeline. All times are in microseconds.
 */
internal class Reel(private val strip: Strip, private val tag: GertieTag, timeline: String = "main", random: () -> Double = Math::random) {
    /** A clip, a wait ([clip] is null) or a [gap]. [lag]: how much later it is on the tape than it is shown */
    private class Run(val clip: IntRange?, val start: Double, var end: Double, val step: Double, var lag: Double, val gap: Boolean = false) { val full = start + (clip?.count() ?: 0) * step }
    /** A frame for the decoder: which one, in the order of decoding, and its time on the tape */
    class Sample(val i: Int, val us: Long)
    /** Something the app is told. [off]: it was called off after it was handed out */
    class Event(val us: Double, val timeline: String? = null, val clip: String? = null, val cue: String? = null) { @Volatile var off = false }

    private val head = Playhead(tag, timeline, random)
    private val runs = ArrayList<Run>(); private val events = ArrayList<Event>(); private var told = emptyList<Event>()
    private var run: Run? = null; private var next = DONE // what is being handed out, and its next frame
    private var end = 0.0; private var lag = 0.0 // of what will be laid out next
    private var out = 0.0 // up to here the decoder has frames
    private var shown = -1L; private var from = Long.MIN_VALUE
    private var settle = -1.0 // the first picture from here on may come late, and everything after it moves with it
    private var quiet = 0 // waits since the last clip
    private var over = false; private var closed = false // nothing more comes; the decoder was told so, and has to start again before it takes anything else
    private var again = -1.0; private var stop = 0.0 // what follows such an end lies here on the tape, and the film before it ended there

    /** The next frame, or null when the timeline is over */
    @Synchronized fun next(): Sample? {
        while (true) {
            val r = run; val c = r?.clip
            if (c != null && next <= c.last) { val i = next++; val t = r.start + (strip.index[i] - c.first) * r.step; out = maxOf(out, t + r.step); return Sample(i, Math.round(t)) }
            val i = if (r == null) -1 else runs.indexOf(r)
            if (i in 0 until runs.size - 1) take(runs[i + 1]) // after a seek, clips that were laid out before come again
            if (i !in 0 until runs.size - 1 && !lay()) { closed = true; return null }
        }
    }
    private fun take(r: Run) { run = r; next = r.clip?.first ?: DONE }
    private fun lay(): Boolean {
        if (over) return false; val n = head.next(); if (n == null) { over = true; return false }
        if (n.clip != null) quiet = 0 else { // waits in a row are one, and one that never ends takes longer than anybody looks
            val w = runs.lastOrNull(); val none = n.seconds.isInfinite() || ++quiet > 1_000_000 || runs.size > 1000; if (none) over = true
            if (!n.first && w != null && w.clip == null && !w.gap) { w.end = if (none) w.start + EVER else w.end + n.seconds * 1e6; end = w.end; take(w); return true }
            if (none) { if (n.first) events += Event(end, timeline = n.timeline); val r = Run(null, end, end + EVER, 0.0, lag); runs += r; end = r.end; take(r); return true }
        }
        val c = n.clip?.let { tag.clips.getValue(it) }; val step = if (c == null) 0.0 else 1e6 / (tag.fps * n.speed); val r = Run(c, end, end + if (c == null) n.seconds * 1e6 else c.count() * step, step, lag)
        if (n.first) events += Event(end, timeline = n.timeline)
        if (c != null) { events += Event(end, clip = n.clip); for ((k, l) in tag.cues) for (f in l) if (f in c) events += Event(end + (f - c.first) * step, cue = k); events.sortBy { it.us } }
        runs += r; end = r.end; take(r); return true
    }

    /** When the frame with this time on the tape is to be shown, or [SKIP]. [now]: where the player is. */
    @Synchronized fun place(us: Long, now: Long): Long {
        val k = runs.indexOfLast { it.start <= us + 1 }; if (k < 0 || runs[k].gap || us < from) return SKIP
        // the first picture after a change took its time, or the phone was busy for long: go on from there instead of running after it
        val late = now - (us - runs[k].lag); if (late > if (settle >= 0 && us >= settle - 1) 0 else 500_000) { for (i in k until runs.size) runs[i].lag -= late; lag -= late }
        return Math.round(us - runs[k].lag)
    }

    /** The frame with this time on the tape is shown now. Returns what the app is told, and when: with this picture, or in the wait after it */
    @Synchronized fun show(us: Long): List<Pair<Event, Long>> {
        shown = us; settle = -1.0; runs.removeAll { it.end < us - 1e6 }; var to = us + 1.0; val k = runs.indexOfLast { it.start <= us + 1 }; val r = runs[k]
        if (us + r.step >= r.end - 1) for (x in runs.drop(k + 1)) if (x.clip != null) break else if (!x.gap) to = x.end - 2
        told = due(to); return told.map { e -> e to Math.round(e.us - runs.last { it.start <= e.us + 1 || it === runs[0] }.lag) }
    }
    private fun due(to: Double): List<Event> { val n = events.count { it.us <= to }; return events.take(n).also { events.subList(0, n).clear() } }
    /** The player has nothing more to show: what is left to tell, and when the last picture has had its time */
    @Synchronized fun rest(): Pair<List<Event>, Long> = if (starts) due(stop - 1) to Math.round(stop - (runs.lastOrNull { !it.gap && it.start < stop }?.lag ?: lag)) else due(Double.MAX_VALUE) to Math.round(end - lag)

    /**
     * Another timeline, from the end of the clip that is shown, or [atOnce]. A wait is cut short.
     * Returns when it begins. If [starts], the player has to [seek] then.
     */
    @Synchronized fun go(timeline: String, now: Long, atOnce: Boolean): Long {
        val k = if (shown < 0) -1 else runs.indexOfLast { it.clip != null && it.start <= shown + 1 }; var r = runs.getOrNull(k)
        for (x in runs.drop(k + 1)) if (x.clip != null) break else if (!x.gap && x.start - x.lag <= now) r = x
        val at = when {
            r == null -> runs.firstOrNull { !it.gap }?.start ?: end // nothing was shown yet
            r.clip == null -> (now + r.lag).coerceIn(r.start, r.end)
            atOnce -> minOf(shown + r.step, r.end).let { (now + r.lag).coerceIn(minOf(shown + 16_000.0, it), it) } // the picture on the screen gets a moment
            else -> r.end
        }
        val base = r?.lag ?: runs.firstOrNull { !it.gap }?.lag ?: lag; val restart = closed || starts
        runs.removeAll { it.start >= at - 1 }; events.removeAll { it.us >= at - 1 }; for (e in told) if (e.us >= at - 1) e.off = true; if (r != null && r.end > at) r.end = at
        end = maxOf(at, out, r?.full ?: 0.0)
        if (end > at + 1) { runs += Run(null, at, end, 0.0, base, true); take(runs.last()) } else { end = at; if (run !in runs) { run = runs.lastOrNull(); next = DONE } }
        lag = base + end - at; settle = end; over = false; quiet = 0; if (restart) { again = end; stop = at }; head.start(timeline)
        return Math.round(at - base)
    }

    /** How long the picture that is shown stays until the next one is due. 0: nothing was shown yet */
    @Synchronized fun stays(): Long {
        val k = if (shown < 0) -1 else runs.indexOfLast { !it.gap && it.start <= shown + 1 }; val r = runs.getOrNull(k) ?: return 0; if (shown + r.step < r.end - 1) return r.step.toLong()
        val n = runs.drop(k + 1).firstOrNull { it.clip != null }; return ((if (n != null) n.start - n.lag else end - lag) - (shown - r.lag)).toLong()
    }

    val starts: Boolean @Synchronized get() = again >= 0
    /** Where a player has to start: at the picture that was shown last, or with the timeline that was asked for after the end. Second: what the app is told before, because the timeline begins with a wait. */
    @Synchronized fun start(): Pair<Long, List<Event>> {
        if (!starts) return (if (shown < 0) 0 else Math.round(shown - runs.last { !it.gap && it.start <= shown + 1 }.lag)) to emptyList()
        while (runs.none { it.clip != null && it.start >= again - 1 } && lay()) { }
        val r = runs.firstOrNull { it.clip != null && it.start >= again - 1 }; return Math.round((r?.start ?: end) - lag) to due((r?.start ?: end) - 2)
    }
    /** The decoder is gone. The next one takes everything anew, from the picture that was shown last */
    @Synchronized fun leave() { closed = false; again = -1.0 }
    /** The player starts here: from the key frame before it. The frames up to it are decoded and not shown */
    @Synchronized fun seek(at: Long) {
        val new = starts; if (new) start(); val r = if (new) runs.firstOrNull { it.clip != null && it.start >= again - 1 } else runs.lastOrNull { it.clip != null && it.start - it.lag <= at + 1 }; again = -1.0; closed = false; settle = -1.0
        run = r ?: runs.lastOrNull(); next = DONE; from = Long.MIN_VALUE; val c = r?.clip ?: return
        val f = c.first + ((at + r.lag - r.start) / r.step + .01).toInt().coerceIn(0, c.count() - 1); next = strip.groups.last { it.first <= f }.first; from = Math.round(r.start + (f - c.first) * r.step) - 1
    }

    companion object { const val SKIP = Long.MIN_VALUE; private const val DONE = Int.MAX_VALUE; private const val EVER = 1e15 } // 31 years
}
