package dev.gertie

import org.junit.Assert.*
import org.junit.Test
import java.io.File

/** The same films and the same cases as the tests for iOS. */
class GertieTagTest {
    private val films = File("../../ios/Tests/GertieTests/Films")
    private fun file(n: String) = File(films, "$n.mp4").also { assertTrue(it.absolutePath, it.exists()) }

    @Test fun readsTheTag() {
        assertEquals(GertieTag(30, mapOf("intro" to (0 until 30), "loop" to (30 until 60)), mapOf("main" to listOf(GertieStep.Play("intro", GertieStep.Times.ONCE, 1.0), GertieStep.Play("loop", GertieStep.Times.FOREVER, 1.0))), emptyMap(), emptyMap(), GertieRect(0, 0, 96, 48), GertieRect(0, 56, 96, 24), GertieTag.Ink.DARK), GertieTag.read(file("good")))
        assertNull(GertieTag.read(file("plain"))); val s = GertieTag.read(file("steps"))!!; assertEquals(mapOf("a" to (0 until 20), "b" to (20 until 35), "c" to (35 until 45), "d" to (45 until 60)), s.clips); assertEquals(mapOf("land" to listOf(37)), s.cues); assertEquals(50, s.still("other"))
        assertEquals(listOf("land") to true, s.onTheWay("main"))
    }

    /** The cases that all players share, written by tests/make-timelines.cjs */
    @Test fun followsTimelinesLikeTheOtherPlayers() {
        val all = Json(File(films, "timelines.json").readText()).read() as Map<*, *>; fun list(m: Any?, k: String) = ((m as Map<*, *>)[k] as List<*>).map { it as Map<*, *> }
        for (p in list(all, "plays")) {
            val random = (p["random"] as List<*>).map { it as Double }; var i = 0; val h = Playhead(GertieTag.parse(p["tag"] as String)) { random[i++ % random.size] }
            for ((k, want) in list(p, "runs").withIndex()) {
                for (g in list(p, "go")) if (g["at"] == k.toDouble()) h.start(g["to"] as String); val r = h.next(); val name = "${p["name"]}, step $k"
                assertEquals(name, want["timeline"], r?.timeline ?: ""); assertEquals(name, want["clip"], if (r == null) "end" else r.clip ?: "hold"); assertEquals(name, want["value"] as Double, if (r == null) 0.0 else if (r.clip != null) r.speed else if (r.seconds.isInfinite()) -1.0 else r.seconds, 1e-6)
            }
        }
        for (w in list(all, "wrong")) assertThrows(w["name"] as String, GertieException::class.java) { GertieTag.parse(w["tag"] as String) }
        for (s in list(all, "stills")) assertEquals(s["tag"] as String, (s["frame"] as Double).toInt(), GertieTag.parse(s["tag"] as String).still(s["timeline"] as String))
        for (s in list(all, "lasts")) assertEquals(s["tag"] as String, s["seconds"] as Double, GertieTag.parse(s["tag"] as String).let { t -> t.lasts(s["timeline"] as String).also { assertEquals(it.isFinite(), t.onTheWay(s["timeline"] as String).second) } }.let { if (it.isInfinite()) -1.0 else it }, 1e-9)
        for (c in list(all, "comments")) { val b = java.util.Base64.getDecoder().decode(c["bytes"] as String) + ByteArray((c["spaces"] as Double).toInt()) { 32 }; assertEquals(c["name"] as String, c["is"], try { if (GertieTag.read(b) == null) "plain" else "tag" } catch (e: GertieException) { "error" }) }
    }

    @Test fun refusesWhatItCannotFollow() {
        for (n in listOf("newer", "garbage", "cut-off")) assertThrows(n, GertieException::class.java) { GertieTag.read(file(n)); Strip(file(n)).copy(59, java.nio.ByteBuffer.allocate(9999)) }
        for (n in listOf("no-frames", "no-pixels", "no-key")) assertThrows(n, GertieException::class.java) { val s = Strip(file(n)); s.tag()!!.check(s) }
        for (n in listOf("good", "steps", "loop-only", "intro-only")) { val s = Strip(file(n)); s.tag()!!.check(s) }
        for (j in listOf("", "[]", "{", "{\"gertie\":1,\"fps\":30,\"loop\":[9,9]}", "{\"gertie\":1,\"fps\":30,\"loop\":[0,9.5]}", "{\"gertie\":true,\"fps\":30,\"loop\":[0,9]}", "{\"gertie\":1,\"fps\":30,\"loop\":[0,9]}x", "{\"gertie\":1,\"fps\":30,\"loop\":[0,99999999999]}", "[".repeat(5000)))
            assertThrows(j.take(60), GertieException::class.java) { GertieTag.parse(j) }
    }

    @Test fun ignoresFieldsItDoesNotKnow() { assertEquals(0 until 9, GertieTag.parse(" { \"gertie\" : 1, \"by\":{\"a\":[true,null,\"\\u00e9\\\"\"]}, \"fps\":30,\"loop\":[0,9] } ").clips["loop"]) }

    @Test fun damagedFilesAreRefusedAndNothingWorse() {
        val good = file("steps").readBytes(); val r = java.util.Random(7); val moov = good.decodeToString(throwOnInvalidSequence = false).let { String(good, Charsets.ISO_8859_1).indexOf("moov") }
        repeat(4000) { val d = good.copyOf(); repeat(1 + r.nextInt(3)) { d[moov + r.nextInt(1800)] = r.nextInt(256).toByte() }; try { val s = Strip(java.nio.ByteBuffer.wrap(d)); val b = java.nio.ByteBuffer.allocate(s.room); for (i in 0 until s.frames) { b.clear(); s.copy(i, b) }; s.tag()?.check(s) } catch (e: GertieException) {} }
        for (n in good.indices step 200) try { Strip(java.nio.ByteBuffer.wrap(good.copyOf(n))) } catch (e: GertieException) {}
    }

    // which frame is shown when, sorted by time as a decoder would give them back
    private fun Reel.take(s: Strip, n: Int): List<Pair<Int, Long>> { val l = ArrayList<Pair<Int, Long>>(); while (l.size < n) { val x = next() ?: break; l += s.index[x.i] to x.us }; return l.sortedBy { it.second } }

    @Test fun handsOutEveryFrameInItsPlace() {
        val s = Strip(file("steps")); val seen = Reel(s, s.tag()!!).take(s, 999); val a = (0 until 20).toList(); val b = (20 until 35).toList(); val c = (35 until 45).toList(); val d = (45 until 60).toList()
        assertEquals(a + b + b + c + d, seen.map { it.first }); assertEquals(1_666_667L, seen[50].second); assertEquals(1_733_333L, seen[51].second); assertEquals(2_833_333L, seen[60].second)
        val g = Strip(file("good")); val l = Reel(g, g.tag()!!).take(g, 150); assertEquals((0 until 60) + (30 until 60) + (30 until 60) + (30 until 60), l.map { it.first }); assertEquals(List(150) { Math.round(it * 1e6 / 30) }, l.map { it.second })
    }

    @Test fun framesBeginWithAStartCode() { val s = Strip(file("steps")); for (o in listOf(java.nio.ByteOrder.BIG_ENDIAN, java.nio.ByteOrder.LITTLE_ENDIAN)) { val b = java.nio.ByteBuffer.allocate(s.room).order(o); s.copy(0, b); assertEquals(listOf<Byte>(0, 0, 0, 1), b.array().take(4)) } }

    /** A player as the real one works: the decoder takes up to [ahead] frames in advance and gives them back in the order of showing */
    private class Machine(val s: Strip, val reel: Reel, val ahead: Int) {
        val inside = ArrayList<Pair<Int, Long>>(); val seen = ArrayList<Pair<Int, Long>>(); val heard = ArrayList<Pair<Long, String>>(); var over = false
        fun fill() { while (!over && inside.size < ahead) { val x = reel.next(); if (x == null) over = true else inside += s.index[x.i] to x.us } }
        /** Shows the next picture, at its time or when the player is there. False when there is none */
        fun step(now: Long = 0): Boolean {
            while (true) {
                fill(); val x = inside.minByOrNull { it.second } ?: return false; inside -= x; val at = reel.place(x.second, maxOf(now, seen.lastOrNull()?.second ?: 0)); if (at == Reel.SKIP) continue
                seen += x.first to at; for ((e, t) in reel.show(x.second)) heard += t to (e.timeline?.let { "timeline $it" } ?: e.cue?.let { "cue $it" } ?: "clip ${e.clip}"); return true
            }
        }
        fun all(n: Int = 999): List<Int> { var i = 0; while (i++ < n && step()) { }; return seen.map { it.first } }
        /** The player starts again, as after the end of a film or with a new decoder */
        fun renew(): Long { reel.leave(); return again() }
        fun again(): Long { inside.clear(); over = false; val (at, _) = reel.start(); reel.seek(at); return at }
    }

    @Test fun goesToAnotherTimeline() {
        val s = Strip(file("steps")); val t = s.tag()!!; val a = 0 until 20; val b = 20 until 35; val other = (45 until 60) + (35 until 45)
        for (ahead in listOf(4, 12, 40)) { // whether or not the decoder has frames of the next clip already, what is shown is the same, and without a pause
            val m = Machine(s, Reel(s, t), ahead); m.all(18); assertEquals(666_667L, m.reel.go("other", 580_000, false)); assertFalse(m.reel.starts)
            assertEquals("$ahead", a + other, m.all()); m.seen.forEachIndexed { i, x -> assertEquals(i * 1e6 / 30, x.second.toDouble(), 1.0) }
            assertEquals(listOf("timeline main", "clip a", "timeline other", "clip d", "clip c", "cue land"), m.heard.map { it.second }); assertEquals(666_667L, m.heard[2].first)
        }
        // the new clip was not ready in time: nothing is left out, all of it moves
        var m = Machine(s, Reel(s, t), 12); m.all(20); m.reel.go("other", 640_000, false); m.step(750_000); assertEquals(45 to 750_000L, m.seen.last()); m.step(); assertEquals(46, m.seen.last().first); assertEquals(783_333.0, m.seen.last().second.toDouble(), 1.0)
        // at once, in the middle of a
        m = Machine(s, Reel(s, t), 12); m.all(7); assertEquals(216_000L, m.reel.go("other", 190_000, true)); assertEquals((0 until 7) + other, m.all())
        // before anything was shown
        m = Machine(s, Reel(s, t), 12); m.fill(); m.reel.go("other", 0, false); assertEquals(other, m.all()); assertEquals(0L, m.seen[0].second); assertEquals("timeline other", m.heard[0].second)
        // a wait is cut short
        m = Machine(s, Reel(s, t), 12); m.all(60); assertEquals(44, m.seen.last().first); val at = m.seen.last().second + 300_000; assertEquals(at.toDouble(), m.reel.go("other", at, false).toDouble(), 1.0); m.step(); assertEquals(45.0, m.seen.last().first.toDouble(), 0.0); assertEquals(at.toDouble(), m.seen.last().second.toDouble(), 1.0)
        // the end was already announced to the decoder: it has to start again there
        m = Machine(s, Reel(s, t), 999); m.all(72); m.reel.go("other", 0, false); assertTrue(m.reel.starts); val end = m.reel.rest().second; m.all(); assertEquals(a + b + b + (35 until 45) + (45 until 60), m.seen.map { it.first })
        assertEquals(end, m.again()); assertFalse(m.reel.starts); m.seen.clear(); assertEquals(other, m.all()); assertEquals(end, m.seen[0].second)
    }

    @Test fun goesOnWithAnotherDecoder() {
        val s = Strip(file("steps")); val m = Machine(s, Reel(s, s.tag()!!), 12); m.all(27); val last = m.seen.last(); m.heard.clear(); assertEquals(last.second, m.again()); m.step(); assertEquals(last, m.seen.last()); assertEquals(0, m.heard.size); assertEquals((27 until 35).toList(), m.all().drop(28).take(8))
    }

    /** The decoder was given back and another timeline is asked for: the clip that was shown still comes to its end, unless it should be at once */
    @Test fun goesToAnotherTimelineWithAnotherDecoder() {
        val s = Strip(file("steps")); val t = s.tag()!!; val a = (0 until 20).toList(); val b = (20 until 35).toList(); val other = (45 until 60) + (35 until 45)
        for (ahead in listOf(4, 12, 999)) for (late in listOf(false, true)) for (now in listOf(false, true)) { // asked for before or after it was given back
            fun ask(m: Machine) { if (late) { m.reel.leave(); m.reel.go("other", 0, now); m.renew() } else { m.reel.go("other", 0, now); m.renew() } }
            var m = Machine(s, Reel(s, t), ahead); m.all(28); ask(m); assertEquals("$ahead $late $now", a + b.take(8) + (if (now) listOf(27) else b.drop(7)) + other, m.all()); assertEquals("timeline other", m.heard.last { it.second.startsWith("timeline") }.second)
            m = Machine(s, Reel(s, t), ahead); m.all(68); ask(m); assertEquals("$ahead $late $now", a + b + b + (35 until 45) + (45 until 53) + (if (now) listOf(52) else (52 until 60).toList()) + other, m.all())
            m = Machine(s, Reel(s, t), ahead); m.fill(); ask(m); assertEquals("$ahead $late $now", other, m.all()) // nothing was shown yet
        }
    }

    /** Timelines asked for at any moment, with decoders of any size: a wrong picture never shows, and no clip is cut off unless it was asked for */
    @Test fun changesQuicklyManyTimes() {
        val s = Strip(file("steps")); val tags = listOf(s.tag()!!, GertieTag.parse("""{"gertie":2,"fps":30,"clips":{"a":[0,20],"b":[20,35],"c":[35,45],"d":[45,60]},"timelines":{"main":[{"repeat":["a",{"hold":[0.1,1]},{"play":"b","times":[1,3],"speed":2.5}]}],"other":[{"hold":0.3},"d",{"go":"main"}],"third":["c"],"wait":[{"repeat":[{"hold":1}]}]}}"""))
        for (seed in 0 until 3000) {
            val r = java.util.Random(seed.toLong()); val t = tags[seed % 2]; val m = Machine(s, Reel(s, t, random = r::nextDouble), 6 + r.nextInt(30)); var asked: String? = null; var now = false; val log = StringBuilder("seed $seed:"); var before: Pair<Int, Long>? = null
            for (k in 0 until 200) {
                if (r.nextInt(12) == 0) { asked = t.timelines.keys.filter { it != "wait" }.let { it[r.nextInt(it.size)] }; now = r.nextInt(3) == 0; log.append(" ${m.seen.lastOrNull()} -> $asked${if (now) " now" else ""}"); m.reel.go(asked, (m.seen.lastOrNull()?.second ?: 0) - r.nextInt(40_000), now) }
                if (r.nextInt(40) == 0) { log.append(" again"); val again = m.reel.starts && r.nextBoolean(); if (again) m.again() else m.renew(); if (!again && m.seen.isNotEmpty()) { m.step(); assertEquals("$log", before, m.seen.last()); continue } }
                if (!m.step()) { if (!m.reel.starts) break; m.again(); assertTrue("$log", m.step()) }
                val x = m.seen.last(); val b = before; val heads = t.clips.filterValues { it.first == x.first }.keys
                if (b == null || asked != null && heads.isNotEmpty()) { val want = asked ?: "main"; val first = t.first(want); assertEquals("$log: $x", first, x.first); if (now) now = false; asked = null }
                else if (x.first != b.first + 1 || heads.isNotEmpty()) { assertTrue("$log: $x after $b", heads.isNotEmpty() && t.clips.values.any { it.last == b.first }) }
                if (b != null) assertTrue("$log: $x after $b", x.second > b.second)
                before = x
            }
        }
    }

    /** Rules that the shared cases say too, and here with what a file can do beyond them */
    @Test fun isStrictAboutTheTag() {
        fun tag(main: String = "\"a\"", more: String = "", clips: String = "\"a\":[0,20]") = "{\"gertie\":2,\"fps\":30,\"clips\":{$clips},\"timelines\":{\"main\":[$main]}$more}"
        val long = "a".repeat(64)
        for (j in listOf(tag(), tag(clips = "\"a\":[0,20],\"$long\":[0,9]"), tag(more = ",\"color\":[0,0,9,9],\"mask\":[9,0,9,9]"), tag("{\"play\":\"a\",\"colour\":1}"), tag(more = ",\"by\":\"\\u00e9 \\/ \\\"\",\"n\":[-0.5e+3,0,1E2]"), tag(clips = "\"a\":[0,20],\"a\":[0,10]"))) GertieTag.parse(j)
        assertEquals(0 until 10, GertieTag.parse(tag(clips = "\"a\":[0,20],\"a\":[0,10]")).clips["a"])
        for (n in listOf("", "1a", "a b", "é", "_a", long + "a", "a\\n")) { assertThrows(n, GertieException::class.java) { GertieTag.parse(tag(clips = "\"a\":[0,20],\"$n\":[0,9]")) }; assertThrows(n, GertieException::class.java) { GertieTag.parse(tag(more = ",\"cues\":{\"$n\":1}")) } }
        for (j in listOf(tag(more = ",\"mask\":[0,0,9,9]"), tag(more = ",\"color\":[0,0,9,9],\"mask\":[8,8,9,9]"), tag("{\"hold\":1,\"times\":2}"), tag("{\"go\":\"main\",\"speed\":1}"), tag("{\"repeat\":[\"a\"],\"speed\":2}"), tag("{\"pick\":[\"a\"],\"times\":2}"), tag("{\"play\":\"a\",\"hold\":null}"), tag("{\"play\":\"a\",\"times\":null}"), tag("{\"play\":null}"),
            tag("\"a\","), tag(more = ","), tag(more = ",\"x\":030"), tag(more = ",\"x\":+30"), tag(more = ",\"x\":30."), tag(more = ",\"x\":.5"), tag(more = ",\"x\":1e"), tag(more = ",\"x\":\"\n\""), tag(more = ",\"x\":\"\t\""), tag(more = ",\"x\":\"\\x\""), tag(more = ",\"x\":\"\\u+123\""), tag(more = ",\"x\":\"" + "a".repeat(70_000) + "\""))) assertThrows(j.take(200), GertieException::class.java) { GertieTag.parse(j) }
    }

    /** What begins like a tag and cannot be read is an error. Any other comment is just a comment */
    @Test fun neverTakesADamagedTagForAPlainVideo() {
        val good = file("steps").readBytes(); val text = String(good, Charsets.ISO_8859_1); val from = text.indexOf("{\"gertie\""); val b = java.nio.ByteBuffer.wrap(good); val data = from - 16; val n = b.getInt(data) - 16; assertEquals("data", text.substring(data + 4, data + 8))
        /** The same file with another comment. moov lies before the pictures, so all that is after it moves */
        fun with(comment: ByteArray): Strip {
            val more = comment.size - n; val out = good.copyOfRange(0, from) + comment + good.copyOfRange(from + n, good.size); val o = java.nio.ByteBuffer.wrap(out)
            for (k in listOf("moov", "udta", "meta", "ilst", "\u00A9cmt", "data")) { val at = text.lastIndexOf(k, from) - 4; o.putInt(at, o.getInt(at) + more) }
            val moved = String(out, Charsets.ISO_8859_1); val c = moved.indexOf("stco"); for (i in 0 until o.getInt(c + 8)) o.putInt(c + 12 + 4 * i, o.getInt(c + 12 + 4 * i) + more); return Strip(java.nio.ByteBuffer.wrap(out))
        }
        val tag = text.substring(from, from + n); assertEquals(GertieTag.parse(tag), with(tag.toByteArray()).tag())
        assertEquals(30, with((tag.dropLast(1) + ",\"x\":\"" + "a".repeat(65_536 - n - 7) + "\"}").toByteArray()).tag()!!.fps)
        for (wrong in listOf((tag.dropLast(1) + ",\"x\":\"" + "a".repeat(65_536 - n - 6) + "\"}").toByteArray(), (tag.dropLast(1) + " ".repeat(90_000) + "}").toByteArray(), tag.dropLast(3).toByteArray(), tag.dropLast(1).toByteArray() + ",\"x\":\"".toByteArray() + byteArrayOf(-61) + "\"}".toByteArray())) assertThrows(GertieException::class.java) { with(wrong).tag() }
        for (plain in listOf("a film with \"gertie\"", "{\"by\":1}", "x".repeat(90_000))) assertNull(with(plain.toByteArray()).tag())
    }

    /** Waits in a row are one, however many. A repeat that only waits never ends */
    @Test fun waitsAsLongAsItIsTold() {
        val s = Strip(file("steps")); fun tag(m: String) = GertieTag.parse("""{"gertie":2,"fps":30,"clips":{"a":[0,20],"b":[20,35]},"timelines":{"main":[$m],"b":["b"],"turn":[{"hold":1},{"go":"turn"}]}}""")
        var m = Machine(s, Reel(s, tag("\"a\",{\"repeat\":[{\"hold\":1}],\"times\":5000},\"b\"")), 5); assertEquals((0 until 35).toList(), m.all()); assertEquals(5000.0 + 20 / 30.0, m.seen[20].second / 1e6, 1e-3); assertEquals(5000 + 35 / 30.0, m.reel.rest().second / 1e6, 1e-3)
        for (w in listOf("{\"repeat\":[{\"hold\":1}]}", "{\"repeat\":[{\"hold\":0}]}", "{\"repeat\":[{\"pick\":[{\"hold\":1},{\"repeat\":[{\"hold\":2}],\"times\":3}]}],\"times\":\"forever\"}", "{\"go\":\"turn\"}")) {
            val t = tag("\"a\",$w"); m = Machine(s, Reel(s, t), 5); assertEquals(w, (0 until 20).toList(), m.all()); assertTrue(w, m.reel.rest().second > 1e14); assertFalse(t.onTheWay("main").second); assertEquals(19, t.still())
            m.reel.go("b", 3_000_000, false); assertTrue(m.reel.starts); m.again(); assertEquals(w, (0 until 35).toList(), m.all()); assertEquals(3_000_000.0, m.seen[20].second.toDouble(), 1.0)
        }
        assertEquals(0, tag("{\"repeat\":[{\"hold\":1}]},\"b\"").still()); assertEquals(20 / 30.0 + 2 * (15 / 60.0 + 3), tag("\"a\",{\"repeat\":[{\"play\":\"b\",\"speed\":2},{\"hold\":[3,5]}],\"times\":[2,9]}").lasts("main"), 1e-9)
    }

    @Test fun beginsWhereItWaits() { assertEquals(0, GertieTag.parse("""{"gertie":2,"fps":30,"clips":{"a":[0,20],"b":[20,35]},"timelines":{"main":[{"pick":[{"repeat":[{"hold":1}]},"a"]},"b"]}}""").first()) }

    @Test fun saysThatAFilmIsNewer() { assertTrue(assertThrows(GertieException::class.java) { GertieTag.parse("""{"gertie":3,"mask":{}}""") }.message!!.contains("newer")) }

    @Test fun aTimelineOfWaitsShowsNothing() { val s = Strip(file("steps")); val m = Machine(s, Reel(s, GertieTag.parse("""{"gertie":2,"fps":30,"clips":{"a":[0,20]},"timelines":{"main":[{"repeat":[{"hold":1}]}]}}""")), 5); assertFalse(m.step()); assertEquals(listOf("main"), m.reel.rest().first.mapNotNull { it.timeline }) }
}
