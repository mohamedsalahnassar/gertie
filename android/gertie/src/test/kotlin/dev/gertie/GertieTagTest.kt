package dev.gertie

import org.junit.Assert.*
import org.junit.Test
import java.io.File

/** The same films as the tests for iOS. */
class GertieTagTest {
    private fun file(n: String) = File("../../ios/Tests/GertieTests/Films/$n.mp4").also { assertTrue(it.absolutePath, it.exists()) }

    @Test fun readsTheTag() {
        assertEquals(GertieTag(30, 0 until 30, 30 until 60, GertieRect(0, 0, 96, 48), GertieRect(0, 56, 96, 24), GertieTag.Ink.DARK), GertieTag.read(file("good")))
        assertNull(GertieTag.read(file("plain"))); assertNull(GertieTag.read(file("loop-only"))!!.intro); assertNull(GertieTag.read(file("intro-only"))!!.loop)
    }

    @Test fun refusesWhatItCannotFollow() {
        for (n in listOf("newer", "garbage")) assertThrows(n, GertieException::class.java) { GertieTag.read(file(n)) }
        for (n in listOf("no-frames", "no-pixels")) assertThrows(n, GertieException::class.java) { GertieTag.read(file(n))!!.check(2_000_000, 96, 80) }
        GertieTag.read(file("good"))!!.check(2_000_000, 96, 80)
        for (j in listOf("", "[]", "{", "{\"gertie\":1,\"fps\":30}", "{\"gertie\":1,\"fps\":0,\"loop\":[0,9]}", "{\"gertie\":1,\"fps\":30,\"loop\":[9,9]}", "{\"gertie\":1,\"fps\":30,\"loop\":[0,9],\"mask\":[0,0,0,5]}", "{\"gertie\":1,\"fps\":30,\"loop\":[0,9.5]}", "{\"gertie\":1,\"fps\":30,\"loop\":[0,9]}x", "{\"gertie\":1,\"fps\":30,\"loop\":[0,99999999999]}", "[".repeat(5000)))
            assertThrows(j.take(60), GertieException::class.java) { GertieTag.parse(j) }
    }

    @Test fun ignoresFieldsItDoesNotKnow() { assertEquals(0 until 9, GertieTag.parse(" { \"gertie\" : 1, \"by\":{\"a\":[true,null,\"\\u00e9\\\"\"]}, \"fps\":30,\"loop\":[0,9] } ").loop) }

    @Test fun aDamagedFileIsNoTag() { val f = File.createTempFile("film", ".mp4"); f.writeBytes(ByteArray(3000) { (it * 31).toByte() }); assertNull(GertieTag.read(f)); f.writeBytes(ByteArray(0)); assertNull(GertieTag.read(f)); f.delete() }
}
