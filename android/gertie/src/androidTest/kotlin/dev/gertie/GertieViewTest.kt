package dev.gertie

import android.app.Activity
import android.content.Intent
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.GLES20
import android.os.Bundle
import android.os.SystemClock
import android.view.TextureView
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.After
import org.junit.Assert.*
import org.junit.Test
import java.io.File
import java.util.concurrent.CopyOnWriteArrayList

class Stage : Activity() {
    lateinit var view: GertieView; lateinit var room: FrameLayout
    override fun onCreate(b: Bundle?) { super.onCreate(b); view = GertieView(this); room = FrameLayout(this).apply { addView(view, FrameLayout.LayoutParams(480, 240)) }; setContentView(room) }
}

/**
 * How much the device itself stands still, whatever the library does: draws nothing worth mentioning a hundred times a second and notes what took too long.
 * An emulator on a busy computer stops for tenths of a second. Only pictures that such a stop explains may be missing in the tests.
 */
private class Weather : Thread("weather") {
    @Volatile private var on = true; @Volatile var lostMs = 0L; private set
    override fun run() {
        val d = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY); EGL14.eglInitialize(d, null, 0, null, 0); val c = arrayOfNulls<EGLConfig>(1); EGL14.eglChooseConfig(d, intArrayOf(EGL14.EGL_RENDERABLE_TYPE, EGL14.EGL_OPENGL_ES2_BIT, EGL14.EGL_SURFACE_TYPE, EGL14.EGL_PBUFFER_BIT, EGL14.EGL_NONE), 0, c, 0, 1, IntArray(1), 0)
        val x = EGL14.eglCreateContext(d, c[0], EGL14.EGL_NO_CONTEXT, intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 2, EGL14.EGL_NONE), 0); val s = EGL14.eglCreatePbufferSurface(d, c[0], intArrayOf(EGL14.EGL_WIDTH, 8, EGL14.EGL_HEIGHT, 8, EGL14.EGL_NONE), 0); EGL14.eglMakeCurrent(d, s, s, x)
        while (on) { val t = SystemClock.elapsedRealtime(); GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT); GLES20.glFinish(); sleep(10); val took = SystemClock.elapsedRealtime() - t; if (took > 30) lostMs += took }
        EGL14.eglMakeCurrent(d, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT); EGL14.eglDestroySurface(d, s); EGL14.eglDestroyContext(d, x); EGL14.eglReleaseThread()
    }
    fun end() { on = false; join() }
}

/** Plays the test films on a device and looks at every picture that is drawn. Each picture in them is a little brighter than the one before. */
class GertieViewTest {
    private val tool = InstrumentationRegistry.getInstrumentation(); private lateinit var stage: Stage; private val weather = Weather().apply { start() }
    private class Seen(val frame: Double, val alpha: Int, val at: Long)
    private val seen = CopyOnWriteArrayList<Seen>(); private val heard = CopyOnWriteArrayList<Pair<String, Long>>()

    private fun open(name: String) = GertieFilm.open(tool.context.assets.open("$name.mp4").readBytes())
    private fun main(f: (GertieView) -> Unit) = tool.runOnMainSync { f(stage.view) }
    private fun hear(k: String) = { n: String -> heard += "$k $n" to SystemClock.elapsedRealtime(); Unit }
    private fun listen(v: GertieView) { v.onTimeline = hear("timeline"); v.onCue = hear("cue"); v.onEnd = hear("end"); v.onError = { e -> heard += "error $e" to 0L } }
    private fun begin(name: String): GertieFilm {
        val film = open(name); stage = tool.startActivitySync(Intent(tool.targetContext, Stage::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) as Stage
        Painter.probe = { g, a -> seen += Seen((g - 40) / 3.0, a, SystemClock.elapsedRealtime()) }; main { listen(it); it.film = film }; return film
    }
    /** Waits no longer than needed, and fails when it does not happen */
    private fun until(what: String, most: Long = 20_000, f: () -> Boolean) { val end = SystemClock.elapsedRealtime() + most; while (!f()) { if (SystemClock.elapsedRealtime() > end) fail("$what did not happen; heard ${words()}, seen ${frames()}"); Thread.sleep(4) } }
    private fun words() = heard.map { it.first }; private fun frames() = seen.map { Math.round(it.frame) }
    private fun gap(i: Int) = seen[i].at - seen[i - 1].at
    @After fun close() { Painter.probe = null; weather.end(); if (::stage.isInitialized) { var r: GertieView.Readings? = null; main { r = it.readings }; r!!.let { println("readings: ${it.decoder}, drawn ${it.drawn}, dropped ${it.dropped}, first ${it.firstPictureMs} ms, longest wait ${it.longestWaitMs} ms, at a join ${it.longestWaitAtJoinMs} ms; the device itself stood still for ${weather.lostMs} ms") }; tool.runOnMainSync { stage.finish() } } }

    /** The frames that were seen are those that were wanted, in this order. A few may be left out at the start, and those that the device itself was too slow for. None may come at the wrong place. */
    private fun follows(want: List<Int>, whole: Boolean = true) {
        var i = 0; var missing = 0
        for (s in seen) { var k = i; while (k < want.size && Math.abs(want[k] - s.frame) > 1.6) k++; while (k + 1 < want.size && Math.abs(want[k + 1] - s.frame) < Math.abs(want[k] - s.frame)) k++; if (k == want.size) { if (i == want.size) break; fail("a picture like ${"%.1f".format(s.frame)} does not come after ${want.take(i).takeLast(3)}; seen: ${frames()}") }; missing += k - i; i = k + 1 }
        if (whole) missing += want.size - i; val most = 4 + (weather.lostMs * 2 / 33).toInt(); println("$missing pictures missing of ${want.size}. The device itself stood still for ${weather.lostMs} ms"); assertTrue("$missing missing, $most allowed; seen: ${frames()}", missing <= most)
    }

    @Test fun playsStepsWaitsAndTellsAboutThem() {
        begin("steps"); until("the end") { "end main" in words() }; val a = 0 until 20; val b = 20 until 35; follows(a + b + b + (35 until 45) + (45 until 60)); assertTrue(seen.all { it.alpha == 255 })
        assertEquals(listOf("timeline main", "cue land", "end main"), words()); assertEquals(4.6 / 3, (heard[2].second - heard[1].second) / 1000.0, .15 + weather.lostMs / 1000.0) // from frame 37 at half speed to the end, with the wait in between
        val wait = seen.zipWithNext { x, y -> y.at - x.at }.max(); assertTrue("the wait was $wait ms", wait in 480..680 + weather.lostMs)
    }
    @Test fun repeatsWithoutAGap() { begin("good"); until("the fourth round") { stage.view.readings.clips >= 5 }; follows((0 until 60) + List(2) { 30 until 60 }.flatten()); assertEquals(listOf("timeline main"), words()) }
    @Test fun aPlainVideoRepeats() { begin("plain"); until("the third round") { stage.view.readings.clips >= 3 }; follows(List(3) { 0 until 60 }.flatten(), whole = false) }
    @Test fun changesAtTheEndOfAClip() {
        begin("steps"); until("frame 27") { seen.any { it.frame > 26 } }; main { assertTrue(it.play("other")); assertFalse(it.play("nothing")) }; until("the end") { "end other" in words() }
        follows((0 until 35) + (45 until 60) + (35 until 45)); assertEquals(listOf("timeline main", "timeline other", "cue land", "end other"), words())
        val i = seen.indexOfFirst { it.frame > 40 }; println("the change at the end of a clip took ${gap(i)} ms")
    }
    @Test fun changesAtOnce() {
        begin("steps"); until("frame 6") { seen.any { it.frame > 5 } }; val n = seen.size; val asked = SystemClock.elapsedRealtime(); main { it.play("other", now = true) }; until("the end") { "end other" in words() }
        val i = seen.indexOfFirst { it.frame > 40 }; assertTrue("$n pictures were there: ${frames()}", i <= n + 4 && seen.take(i).maxOf { it.frame } < 16); println("the change at once took ${gap(i)} ms, ${seen[i].at - asked} ms after it was asked for")
    }
    @Test fun playsAgainAfterTheEnd() { begin("steps"); main { it.play("other") }; until("the end") { "end other" in words() }; Thread.sleep(200); seen.clear(); val asked = SystemClock.elapsedRealtime(); main { it.play("other") }; until("the second end") { words().count { it == "end other" } == 2 }; follows((45 until 60) + (35 until 45)); println("the change after the end took ${seen[0].at - asked} ms") }
    @Test fun restsWhenNobodyLooks() { begin("good"); until("some pictures") { seen.size > 20 }; main { it.isActive = false }; Thread.sleep(200); val n = seen.size; Thread.sleep(400); assertEquals(n, seen.size); main { it.isActive = true }; until("more pictures") { seen.size > n + 10 }; assertEquals(seen[n - 1].frame, seen[n].frame, 2.7) }

    private fun sh(c: String) = tool.uiAutomation.executeShellCommand(c).use { android.os.ParcelFileDescriptor.AutoCloseInputStream(it).readBytes().decodeToString().trim() }

    /** As in a list that scrolls, or when the app goes to the background: the window takes the surface away and gives another */
    @Test fun goesOnWhenItComesBack() {
        begin("steps"); until("frame 25") { seen.any { it.frame > 24 } }; tool.runOnMainSync { stage.room.removeView(stage.view) }; Thread.sleep(100); val n = seen.size; Thread.sleep(200); assertEquals(n, seen.size)
        tool.runOnMainSync { stage.room.addView(stage.view) }; until("the end") { "end main" in words() }
        assertEquals("the picture is not the one it stopped at: ${frames()}", seen[n - 1].frame, seen[n].frame, 2.7); seen.removeAt(n); val b = 20 until 35; follows((0 until 20) + b + b + (35 until 60)); assertEquals(listOf("timeline main", "cue land", "end main"), words())
    }
    /** In a page that scrolls. Nobody tells the view, and it still gives its decoder back and goes on where it was */
    @Test fun restsWhenItIsScrolledAway() {
        begin("steps"); lateinit var page: ScrollView; until("some pictures") { seen.size > 5 }
        tool.runOnMainSync { stage.room.removeView(stage.view); page = ScrollView(stage).apply { addView(LinearLayout(stage).apply { orientation = LinearLayout.VERTICAL; addView(stage.view, 480, 240); addView(View(stage), 480, 9000) }) }; stage.room.addView(page) }
        until("frame 25") { seen.any { it.frame > 24 } }; tool.runOnMainSync { page.scrollTo(0, 260) }; Thread.sleep(300); val near = seen.size; Thread.sleep(150); assertTrue("just outside it goes on", seen.size > near || "end main" in words())
        tool.runOnMainSync { page.scrollTo(0, 3000) }; Thread.sleep(400); val n = seen.size; Thread.sleep(300); assertEquals(n, seen.size); val stopped = seen[n - 1].frame
        until("the decoder is given back") { !decodes() }; tool.runOnMainSync { page.scrollTo(0, 0) }; until("the end") { "end main" in words() }; assertEquals("${frames()}", stopped, seen[n].frame, 2.7); assertEquals(listOf("timeline main", "cue land", "end main"), words())
    }
    /** As in a column of Compose: the parents do not cut anything off, and the view is laid out below the window. Without a decoder until it comes near */
    @Test fun beginsWhenItComesNear() {
        begin("steps"); tool.runOnMainSync { stage.view.film = null; stage.room.removeView(stage.view) }; seen.clear(); heard.clear(); lateinit var loose: FrameLayout; val film = open("steps")
        tool.runOnMainSync { loose = object : FrameLayout(stage) { override fun onLayout(c: Boolean, l: Int, t: Int, r: Int, b: Int) { getChildAt(0).layout(0, 9000, 480, 9240) } }.apply { clipChildren = false; addView(stage.view, 480, 240) }; stage.room.addView(loose); stage.view.film = film }
        Thread.sleep(800); assertEquals(0, seen.size); assertFalse(decodes()); assertEquals(emptyList<String>(), words()); tool.runOnMainSync { stage.view.offsetTopAndBottom(-9000) }; until("the end") { "end main" in words() }; follows((0 until 20) + List(2) { 20 until 35 }.flatten() + (35 until 60))
    }
    private fun decodes(): Boolean { var r = false; main { v -> r = GertieView::class.java.getDeclaredField("player").apply { isAccessible = true }.get(v) != null }; return r }
    /** Asked for while there is no decoder: the clip that was running still comes to its end, unless it should be at once */
    @Test fun changesWithoutADecoder() {
        val film = begin("steps"); until("frame 5") { seen.any { it.frame > 4 } }; main { it.release() }; Thread.sleep(200); val n = seen.size; val stopped = Math.round(seen[n - 1].frame).toInt()
        main { it.play("other"); assertEquals("main", it.timeline); it.isActive = false; it.isActive = true }; until("the end") { "end other" in words() }; assertEquals("${frames()}", stopped.toDouble(), seen[n].frame, 1.6); seen.removeAt(n)
        val other = (45 until 60) + (35 until 45); follows((0 until 20) + other); assertEquals(listOf("timeline main", "timeline other", "cue land", "end other"), words())
        seen.clear(); heard.clear(); main { it.film = null; it.film = film }; until("frame 5 again") { seen.any { it.frame > 4 } }; main { it.release(); it.play("other", now = true) }; until("the other end") { "end other" in words() }
        assertTrue("${frames()}", seen.none { it.frame in 14.0..42.0 && seen.indexOf(it) < 12 }); assertEquals(listOf("timeline main", "timeline other", "cue land", "end other"), words())
    }
    /** What an app hears comes after its own call has returned, with and without animations */
    @Test fun neverCallsBackAtOnce() {
        val film = begin("steps"); var inside = false; val wrong = ArrayList<String>(); fun check(k: String): (String) -> Unit = { n -> if (inside) wrong += "$k $n"; heard += "$k $n" to 0L }
        fun call(f: (GertieView) -> Unit) = main { inside = true; f(it); inside = false }
        main { it.onTimeline = check("timeline"); it.onClip = check("clip"); it.onCue = check("cue"); it.onEnd = check("end") }
        fun round() { heard.clear(); call { it.film = null; it.film = film }; until("the end") { "end main" in words() }; call { it.play("other") }; until("the other end") { "end other" in words() }; call { it.play("main"); it.play("other", now = true) }; until("the last end") { words().count { w -> w == "end other" } == 2 }; call { it.show(null); it.show(film, "other") }; until("the new end") { words().count { w -> w == "end other" } == 3 } }
        round(); withoutAnimations { round() }; assertEquals(emptyList<String>(), wrong)
    }
    /** A mask that is white beside dark colours, and the other way round: at no edge may one be seen in the other */
    @Test fun thePartsDoNotRunIntoEachOther() {
        val f = begin("edges"); tool.runOnMainSync { stage.view.layoutParams = FrameLayout.LayoutParams(480, 384) }; until("the end") { "end main" in words() }; Thread.sleep(300)
        lateinit var b: android.graphics.Bitmap; tool.runOnMainSync { b = ((stage.view as ViewGroup).getChildAt(0) as TextureView).bitmap!! }
        for ((name, p) in listOf("poster" to f.poster, "view" to b)) {
            val w = p.width; val h = p.height; fun at(x: Int, y: Int) = p.getPixel(x, y).let { c -> listOf(24, 16, 8, 0).map { c ushr it and 255 } }
            val mid = at(w / 2, h / 2)
            val edges = mapOf("left" to (0 to h / 2), "right" to (w - 1 to h / 2), "top" to (w / 2 to 0), "bottom" to (w / 2 to h - 1), "corner" to (w - 1 to h - 1)).mapValues { (_, q) -> at(q.first, q.second) }; println("missing colour at the edges, $name $w x $h: middle $mid, $edges")
            for ((e, c) in edges) assertTrue("$name, $e: $c instead of $mid", c.zip(mid).all { (x, y) -> Math.abs(x - y) <= 3 })
        }
    }
    /** The emulator spreads the colours to every pixel before the painter sees them, phones do it in the painter. So here it gets a picture that is only half as fine, as the colours of a video are */
    @Test fun theColoursAreHalfAsFine() {
        val film = open("edges"); val s = film.strip; val dark = 0xFF1331A1.toInt(); val at = java.util.concurrent.CountDownLatch(1); val drawn = java.util.concurrent.CountDownLatch(1)
        val half = android.graphics.Bitmap.createBitmap(s.width / 2, s.height / 2, android.graphics.Bitmap.Config.ARGB_8888); for (y in 0 until half.height) for (x in 0 until half.width) half.setPixel(x, y, if ((x in 16..95 || x > 103) && !(x in 120..199 && y in 16..79) && (x > 103 || y in 16..79)) dark else -1)
        val p = Painter(android.graphics.SurfaceTexture(false).apply { setDefaultBufferSize(480, 384) }, 480, 384, GertieView.Fit.STRETCH, film, GertieView.Readings(), object : Painter.Teller { override fun open(p: Painter) = at.countDown(); override fun first(p: Painter) = drawn.countDown(); override fun failed(p: Painter, e: Exception) = throw e })
        assertTrue(at.await(5, java.util.concurrent.TimeUnit.SECONDS)); (Painter::class.java.getDeclaredField("from").apply { isAccessible = true }.get(p) as android.graphics.SurfaceTexture).setDefaultBufferSize(half.width, half.height)
        p.input.lockCanvas(null).let { it.drawBitmap(half, 0f, 0f, null); p.input.unlockCanvasAndPost(it) }; assertTrue(drawn.await(5, java.util.concurrent.TimeUnit.SECONDS)); val b = p.close(true)!!
        val wrong = HashMap<String, Int>(); for (y in 0 until b.height) for (x in 0 until b.width) { val c = b.getPixel(x, y); if (c != dark) wrong.merge(Integer.toHexString(c), 1, Int::plus) }; println("the change of colour at the edges, half as fine: ${wrong.size} other colours, $wrong".take(400)); assertEquals("$wrong", 0, wrong.size)
    }
    /** One film takes the place of another. The room behind them is red, so a gap is seen, and "main" of the new film begins almost black, so a wrong picture is seen too */
    @Test fun oneFilmTakesThePlaceOfAnother() {
        fun film(plan: String) = GertieFilm.open(tool.context.assets.open("steps.mp4").readBytes()).also { GertieFilm::class.java.getDeclaredField("plan").apply { isAccessible = true }.set(it, GertieTag.parse("""{"gertie":2,"fps":30,"clips":{"a":[0,20],"b":[20,35],"c":[35,45],"d":[45,60]},"timelines":{$plan}}""")) }
        val light = film(""""main":[{"play":"d","times":"forever"}]"""); val next = film(""""main":["a"],"b":["b"]"""); val other = film(""""main":["a"],"c":["c"]""")
        begin("tiny"); tool.runOnMainSync { stage.room.setBackgroundColor(-65536); stage.view.layoutParams = FrameLayout.LayoutParams(480, 240).apply { topMargin = 800 } }; Painter.probe = null; val drawn = CopyOnWriteArrayList<Double>(); val v = stage.view; var most = 0L
        val thread = android.os.HandlerThread("eye").apply { start() }; val hand = android.os.Handler(thread.looper); val b = android.graphics.Bitmap.createBitmap(1, 1, android.graphics.Bitmap.Config.ARGB_8888)
        /** A point of the upper half, which the film covers, as it is on the screen: frame of the strip, or -1 for the room behind */
        fun look(): Double? { val p = IntArray(2); v.getLocationInWindow(p); val x = p[0] + 240; val y = p[1] + 60; val done = java.util.concurrent.CountDownLatch(1); var ok = false
            android.view.PixelCopy.request(stage.window, android.graphics.Rect(x, y, x + 1, y + 1), b, { ok = it == 0; done.countDown() }, hand); done.await(); val c = b.getPixel(0, 0); return if (!ok) null else if ((c shr 16 and 255) - (c shr 8 and 255) > 40) -1.0 else ((c shr 8 and 255) - 40) / 3.0 }
        fun swap(name: String, may: List<ClosedFloatingPointRange<Double>>, end: ClosedFloatingPointRange<Double>, still: Boolean = false, change: () -> Unit) {
            main { it.isActive = true; it.film = null; it.film = light }; val from = 43.5..61.0; var c = 0; until("the old film") { val l = look(); if (l != null && l in from) c++ else c = 0; c > 12 && (still || v.readings.drawn > 5) }
            Painter.probe = { g, _ -> drawn += (g - 40) / 3.0 }; val seen = ArrayList<Double>(); val began = SystemClock.elapsedRealtime(); val t = Thread { change() }.apply { start() }
            while (SystemClock.elapsedRealtime() - began < if (!t.isAlive && seen.lastOrNull()?.let { it in end } == true) 1500 else 15_000) look()?.let { seen += it }; t.join(); Painter.probe = null
            val all = seen.map { Math.round(it) }; println("the place of another, $name: ${seen.size} looks, ${all.fold(ArrayList<Long>()) { a, x -> if (a.lastOrNull() != x) a += x; a }}, the call took $most ms"); most = 0
            val ways = listOf(from) + may + listOf(end); var i = 0; for (s in seen) { while (i < ways.size && s !in ways[i]) i++; assertTrue("$name: ${"%.1f".format(s)} in $all", i < ways.size) }; assertTrue("$name: $all", seen.last() in end)
        }
        fun now(f: (GertieView) -> Unit) = main { val t = SystemClock.elapsedRealtime(); f(it); most = maxOf(most, SystemClock.elapsedRealtime() - t) }
        val b1 = 18.5..35.5; val c1 = 33.5..45.5
        fun round(still: Boolean) {
            val k = if (still) " without animations" else ""
            swap("show$k", emptyList(), b1, still) { now { it.show(next, "b") } }; swap("show, now$k", emptyList(), b1, still) { now { it.show(next, "b", now = true) } }
            swap("film and play$k", emptyList(), b1, still) { now { it.film = next; it.play("b") } }; swap("film and play, now$k", emptyList(), b1, still) { now { it.film = next; it.play("b", now = true) } }
            swap("null in between$k", emptyList(), b1, still) { now { it.film = null; it.show(next, "b") } }
            swap("many$k", listOf(18.5..45.5), b1, still) { for (i in 0 until 6) { now { if (i % 2 == 0) it.show(other, "c") else it.show(next, "b") }; Thread.sleep(listOf(0L, 5, 20, 60, 110, 0)[i]) } }
        }
        round(false); swap("not active", emptyList(), 18.5..21.5) { now { it.isActive = false; it.show(next, "b") } }; assertEquals("none", v.readings.decoder)
        withoutAnimations { main { it.film = null }; round(true) }
        main { it.isActive = true; it.film = null }; Thread.sleep(200); assertEquals(-1.0, look()!!, 0.0); assertTrue("the old film was drawn on", drawn.none { it < 17 }); thread.quit()
    }
    /** What an app writes into its log should help the one who reads it */
    @Test fun saysWhatIsWrong() {
        val f = open("steps"); val e = assertThrows(GertieException::class.java) { f.still("dance") }; assertEquals("The film has no timeline called \"dance\". It has main, other.", e.message)
        for (n in listOf("newer", "garbage", "cut-off", "no-frames", "no-pixels", "no-key")) { val m = assertThrows(GertieException::class.java) { open(n) }.message!!; println("refused, $n: $m"); assertTrue(m, m.first().isUpperCase() && m.endsWith(".")) }
    }
    /** The films of the repository, as large as they are. The view shows what the still picture of the film shows, up to its edges */
    @Test fun sendingWithAllItsEnds() {
        val f = begin("send"); size(600, 600); fun ends(n: String) { main { assertTrue(it.play(n)) }; until("the end of $n") { "end $n" in words() }; same("send $n", f.still(n)) }
        fun goes(n: String, to: String) { heard.clear(); main { assertTrue(it.play(n)) }; until("$n goes to $to") { words().filter { it.startsWith("timeline") } == listOf("timeline $n", "timeline $to") } }
        until("rest") { "timeline rest" in words() }; main { it.play("work") }; until("the work") { "cue start" in words() }; ends("done"); goes("again", "work"); ends("fail"); goes("reset", "rest"); main { it.play("work") }; until("work again") { "timeline work" in words() }; ends("done"); goes("back", "rest")
    }
    @Test fun aFilmWithItsMaskBesideIt() {
        val f = begin("splash"); size(780, 1688); until("the wait") { "timeline wait" in words() }; main { it.isActive = false }; same("splash", f.poster)
        main { it.isActive = true; it.play("leave") }; until("the end") { "end leave" in words() }; assertTrue("cue through" in words()); Thread.sleep(300); val b = picture(); assertEquals("nothing is left", 0, (0 until b.height step 9).maxOf { y -> (0 until b.width step 9).maxOf { b.getPixel(it, y) ushr 24 } })
    }
    @Test fun turnsPages() {
        val f = begin("tour"); size(1080, 1080); val clips = CopyOnWriteArrayList<String>(); main { it.onClip = { n -> clips += n } }
        for ((n, clip) in listOf("one" to "home", "two" to "sail", "three" to "beach", "back_two" to "sail", "back_one" to "home")) { if (n != "one") main { it.play(n) }; until(n) { clips.lastOrNull() == clip }; main { it.isActive = false }; same("tour $n", f.still(n)); clips.clear(); main { it.isActive = true } }
    }
    private fun size(w: Int, h: Int) = tool.runOnMainSync { stage.view.layoutParams = FrameLayout.LayoutParams(w, h) }
    private fun picture(): android.graphics.Bitmap { lateinit var b: android.graphics.Bitmap; tool.runOnMainSync { b = ((stage.view as ViewGroup).getChildAt(0) as TextureView).bitmap!! }; return b }
    /** The emulator takes HDTV colours for those of older television, which makes 9 of 255 on a green film. A gap or a mask that comes into the picture makes far more */
    private fun same(name: String, still: android.graphics.Bitmap) {
        Thread.sleep(300); val b = picture(); assertEquals(still.width to still.height, b.width to b.height); File(tool.targetContext.cacheDir, "$name.png").outputStream().use { b.compress(android.graphics.Bitmap.CompressFormat.PNG, 90, it) }
        fun off(x: Int, y: Int): Int { val p = b.getPixel(x, y); val q = still.getPixel(x, y); val a = p ushr 24; val c = q ushr 24; return (listOf(16, 8, 0).map { Math.abs((p shr it and 255) * a - (q shr it and 255) * c) / 255 } + Math.abs(a - c)).max() }
        val w = b.width; val h = b.height; val all = (0 until h step 5).flatMap { y -> (0 until w step 5).map { off(it, y) } }.average()
        val edges = mapOf("left" to (0 until h).map { off(0, it) }, "right" to (0 until h).map { off(w - 1, it) }, "top" to (0 until w).map { off(it, 0) }, "bottom" to (0 until w).map { off(it, h - 1) }).mapValues { it.value.average() }
        println("beside the still, $name: ${"%.1f".format(all)} of 255 on average, ${edges.mapValues { "%.1f".format(it.value) }}"); assertTrue("$name: $all", all < 10); assertTrue("$name: $edges", edges.values.all { it < 20 })
    }
    /** Another screen covers this one and goes away again. No beginning again */
    @Test fun goesOnAfterAnotherScreen() {
        begin("good"); until("the loop") { stage.view.readings.clips >= 2 }; val other = tool.startActivitySync(Intent(tool.targetContext, Stage::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_MULTIPLE_TASK)); until("rest") { val n = seen.size; Thread.sleep(250); n == seen.size }; val n = seen.size
        tool.runOnMainSync { other.finish() }; until("more") { seen.size > n + 15 }; assertTrue("${frames()}", seen.drop(n).all { it.frame > 28 }); assertEquals(listOf("timeline main"), words())
    }
    /** Whatever an app does in whatever order, the film still plays, and the last wish counts */
    @Test fun survivesAnImpatientApp() {
        val film = begin("steps"); val films = listOf(film, open("good"), open("plain"), null, film); val r = java.util.Random(5)
        for (i in 0 until 60) { main { v -> when (r.nextInt(6)) { 0 -> v.film = films[r.nextInt(films.size)]; 1 -> v.isActive = !v.isActive; 2 -> v.release(); 3 -> v.fit = GertieView.Fit.entries[r.nextInt(3)]; else -> v.play(listOf("main", "other", "no")[r.nextInt(3)], r.nextBoolean()) } }; Thread.sleep(r.nextInt(90).toLong()) }
        main { it.fit = GertieView.Fit.CROP; it.isActive = true; it.film = null; it.film = film; it.play("other") }; seen.clear(); heard.clear(); until("the end") { "end other" in words() }; follows((45 until 60) + (35 until 45)); assertEquals(listOf("timeline other", "cue land", "end other"), words())
    }
    @Test fun severalAtOnce() {
        val film = begin("good"); val more = ArrayList<GertieView>(); main { v -> for (i in 1..3) GertieView(v.context).also { it.film = film; more += it; stage.room.addView(it, FrameLayout.LayoutParams(200, 100).apply { topMargin = 260 * i }) } }
        until("the loop in all of them") { (more + stage.view).all { it.readings.clips >= 3 } }; println("four at once, left out: ${(more + stage.view).map { "${it.readings.dropped} of ${it.readings.drawn}" }}")
    }
    private fun withoutAnimations(f: () -> Unit) {
        val before = sh("settings get global animator_duration_scale"); sh("settings put global animator_duration_scale 0")
        try { f() } finally { sh(if (before == "null") "settings delete global animator_duration_scale" else "settings put global animator_duration_scale $before") }
    }
    @Test fun standsStillWithoutAnimations() = withoutAnimations {
        begin("steps"); until("the end") { "end main" in words() }; main { it.play("other") }; until("the other end") { "end other" in words() }; assertEquals("none", stage.view.readings.decoder); assertEquals(0, seen.size); assertEquals(listOf("timeline main", "cue land", "end main", "timeline other", "cue land", "end other"), words())
    }
    /** An app that plays on from what it hears would go round without a pause when nothing moves. The first end comes at once, every other when it would have come, and at least a second later */
    @Test fun doesNotSpinWithoutAnimations() = withoutAnimations {
        val film = begin("steps"); until("the end") { "end main" in words() }
        for ((from, late) in listOf("end" to false, "cue" to false, "end" to true)) { fun again(v: GertieView) { if (late) v.postDelayed({ v.play("other") }, 16) else v.play("other") }
            heard.clear(); val asked = SystemClock.elapsedRealtime()
            main { v -> v.onEnd = { n -> hear("end")(n); if (from == "end") again(v) }; v.onCue = { n -> hear("cue")(n); if (from == "cue") again(v) }; v.film = null; v.film = film }
            until("the first $from") { words().any { it.startsWith(from) } }; assertTrue("at once", heard.first { it.first.startsWith(from) }.second - asked < 700 + weather.lostMs); Thread.sleep(3500); val n = heard.count { it.first.startsWith(from) }; println("with play() ${if (late) "just after" else "in"} on$from: $n in 3.5 s, ${heard.size} calls in all")
            assertTrue("$n: ${words()}", n in 3..5); val gaps = heard.filter { it.first.startsWith(from) }.zipWithNext { a, b -> b.second - a.second }; assertTrue("$gaps", gaps.all { it >= 950 })
        }
        // one that never ends still tells its cues, a second later
        val f = GertieFilm.open(tool.context.assets.open("steps.mp4").readBytes()); GertieFilm::class.java.getDeclaredField("plan").apply { isAccessible = true }.set(f, GertieTag.parse("""{"gertie":2,"fps":30,"clips":{"a":[0,20],"c":[35,45]},"timelines":{"main":["a"],"rest":[{"play":"c","times":"forever"}]},"cues":{"land":37}}"""))
        main { v -> listen(v); heard.clear(); v.onEnd = { n -> hear("end")(n); v.play("rest") }; v.film = f }; until("the cue") { "cue land" in words() }; assertEquals(listOf("timeline main", "end main", "timeline rest", "cue land"), words()); assertTrue("${heard[3].second - heard[1].second}", heard[3].second - heard[1].second in 950..1500 + weather.lostMs); main { it.film = film }
        main { v -> listen(v); heard.clear(); v.play("other") }; until("at once again") { "end other" in words() }
    }
    /** After the clip comes a wait without end. Its picture stays, there is no onEnd, and another timeline still begins at once */
    @Test fun waitsWithoutAnEnd() {
        begin("steps"); val bytes = tool.context.assets.open("steps.mp4").readBytes(); val plan = GertieTag.parse("""{"gertie":2,"fps":30,"clips":{"a":[0,20],"c":[35,45]},"timelines":{"main":["a",{"go":"rest"}],"rest":[{"repeat":[{"hold":1}]}],"only":[{"repeat":[{"hold":[0,2]}]}],"c":["c"]}}""")
        val f = GertieFilm.open(bytes); GertieFilm::class.java.getDeclaredField("plan").apply { isAccessible = true }.set(f, plan)
        main { it.film = f; seen.clear(); heard.clear() }; until("the wait") { "timeline rest" in words() }; Thread.sleep(1500); assertEquals(listOf("timeline main", "timeline rest"), words()); follows((0 until 20).toList()); assertEquals("rest", stage.view.timeline)
        val asked = SystemClock.elapsedRealtime(); main { it.play("c") }; until("the end") { "end c" in words() }; assertTrue(SystemClock.elapsedRealtime() - asked < 1500 + weather.lostMs); main { it.play("only") }; until("the other wait") { "timeline only" in words() }; Thread.sleep(1200); assertEquals("timeline only", words().last())
    }
    @Test fun sixtyPicturesASecondAndUpright() { val f = begin("sixty"); assertTrue(f.poster.height == 2 * f.poster.width); assertEquals(0, f.poster.getPixel(40, 150) ushr 24); until("the loop") { stage.view.readings.clips >= 4 }; println("60 a second: ${stage.view.readings.drawn} drawn, ${stage.view.readings.dropped} left out"); assertEquals(listOf("timeline main", "timeline rest"), words()) }
    @Test fun aVerySmallFilm() { begin("tiny"); until("the end") { "end main" in words() }; follows((0 until 60).toList()) }
    @Test fun h265() { begin("hevc"); until("the end") { "end main" in words() }; follows((30 until 60) + (0 until 30)) }
    /** A video from a phone, with sound and to be turned upright. The upper third is bright */
    @Test fun aVideoToBeTurned() {
        val f = begin("turned"); assertEquals(120 to 160, f.poster.width to f.poster.height); assertTrue((f.poster.getPixel(60, 20) and 255) > 200 && (f.poster.getPixel(60, 100) and 255) < 90)
        main { it.fit = GertieView.Fit.STRETCH }; until("pictures") { seen.size > 20 }; assertTrue(frames().toString(), seen.last().frame > 55) // the probe looks near the upper edge
    }
    /** The index of the file is good and its pictures are not. Whatever the decoder makes of it, the app goes on, and the next film plays */
    @Test fun aFilmWithDamagedPictures() {
        val good = tool.context.assets.open("steps.mp4").readBytes(); val moov = String(good, Charsets.ISO_8859_1).indexOf("mdat") + 200; begin("good"); val r = java.util.Random(3)
        for (k in 0 until 3) { val bad = good.copyOf(); repeat(60) { bad[moov + r.nextInt(good.size - moov)] = r.nextInt(256).toByte() }; val f = runCatching { GertieFilm.open(bad.inputStream()) }.getOrNull(); if (f != null) { heard.clear(); main { it.film = f }; until("an end or an error") { words().any { it.startsWith("end") || it.startsWith("error") } } } }
        heard.clear(); main { it.film = open("tiny") }; until("the end") { "end main" in words() }
    }
    /** For Compose, which says the same again and again */
    @Test fun showsWhatItIsTold() {
        val film = begin("steps"); fun say(t: String, again: Int = 0) = main { v -> repeat(5) { v.show(film, t, again) } }
        say("main"); until("the end") { "end main" in words() }; say("other"); until("the other end") { "end other" in words() }; say("other", 1); until("the other end once more") { words().count { it == "end other" } == 2 }
        assertEquals(listOf("timeline main", "end main", "timeline other", "end other", "timeline other", "end other"), words().filter { !it.startsWith("cue") })
    }
    /** The view is measured like a picture of the film, and what it shows can be another shape */
    @Test fun takesTheShapeOfTheFilm() {
        val f = begin("sixty")
        fun size(w: Int, h: Int) = stage.view.let { it.measure(w, h); it.measuredWidth to it.measuredHeight }
        fun at(m: Int, n: Int) = View.MeasureSpec.makeMeasureSpec(n, m)
        val most = View.MeasureSpec.AT_MOST; val just = View.MeasureSpec.EXACTLY; val free = View.MeasureSpec.UNSPECIFIED; val d = tool.targetContext.resources.displayMetrics.density
        main { assertEquals(300 to 600, size(at(just, 300), at(free, 0))); assertEquals(300 to 400, size(at(just, 300), at(most, 400))); assertEquals(100 to 200, size(at(most, 900), at(just, 200))); assertEquals(50 to 100, size(at(most, 50), at(most, 900))); assertEquals(Math.round(80 * d / 3) to Math.round(160 * d / 3), size(at(free, 0), at(free, 0))); assertEquals(7 to 9, size(at(just, 7), at(just, 9))) }
        assertEquals(setOf("main", "rest"), f.timelines)
    }
}
