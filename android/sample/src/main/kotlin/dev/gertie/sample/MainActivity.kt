package dev.gertie.sample

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.widget.ImageView
import android.widget.ScrollView
import dev.gertie.GertieFilm
import org.json.JSONObject
import java.util.concurrent.Executors

/** One line of films.json. It has more fields, for the web page and the tool; the player needs none of them */
class Entry(val id: String, val title: String, val note: String, val file: String) {
    companion object {
        fun films(c: Context): List<Entry> = runCatching { val l = JSONObject(c.assets.open("films.json").reader().use { it.readText() }).getJSONArray("films"); List(l.length()) { l.getJSONObject(it) }.map { Entry(it.getString("id"), it.getString("title"), it.optString("note"), it.getString("file")) } }.getOrDefault(emptyList())
        /** From the tests of the library: what happens with files that are not as they should be */
        val odd = listOf(
            Entry("plain", "Plain video", "No timeline inside: all of it repeats", "odd/plain.mp4"), Entry("steps", "Test strip", "Every picture a little brighter than the last", "odd/steps.mp4"),
            Entry("newer", "From the future", "Made for a later version, so it is refused", "odd/newer.mp4"), Entry("cut-off", "Half a file", "A download that broke off, so it is refused", "odd/cut-off.mp4"),
        )
    }
}

/** Films are opened one after another, away from the main thread */
object Opener {
    private val work = Executors.newSingleThreadExecutor(); private val main = Handler(Looper.getMainLooper())
    fun <T> open(c: Context, file: String, use: (GertieFilm) -> T, then: (Result<T>) -> Unit) { val a = c.applicationContext.assets; work.execute { val r = runCatching { use(GertieFilm.open(a.open(file))) }; main.post { then(r) } } }
    fun open(c: Context, file: String, then: (Result<GertieFilm>) -> Unit) = open(c, file, { it }, then)
}

/** The list */
class MainActivity : Screen() {
    override fun onCreate(state: Bundle?) {
        super.onCreate(state); val list = column().apply { setPadding(dp(20), 0, dp(20), dp(24)) }
        fun section(name: String) = list.addView(text(name, 14f, R.color.soft, true).apply { isAccessibilityHeading(this) }.at(top = 20, bottom = 8))
        section("In use"); list.addView(line("Sending photos", "The film waits for the work and says when it is done", null) { startActivity(Intent(this, SendActivity::class.java)) }); list.addView(line("All at once", "A grid that scrolls. The four films that are seen best play", null) { startActivity(Intent(this, WallActivity::class.java)) })
        section("Films"); Entry.films(this).forEach { e -> list.addView(film(e)) }; section("Odd files"); Entry.odd.forEach { e -> list.addView(film(e)) }
        show("Gertie", ScrollView(this).apply { isVerticalScrollBarEnabled = false; addView(list) }, back = false)
    }
    private fun isAccessibilityHeading(v: android.view.View) { if (android.os.Build.VERSION.SDK_INT >= 28) v.isAccessibilityHeading = true }
    private fun film(e: Entry): android.view.View {
        val picture = ImageView(this).apply { background = Ground.CHECKS.drawable(dp(6)); scaleType = ImageView.ScaleType.FIT_CENTER }
        Opener.open(this, e.file, { f -> val b = f.poster; val s = minOf(1f, dp(88).toFloat() / b.width, dp(60).toFloat() / b.height); Bitmap.createScaledBitmap(b, maxOf(1, Math.round(b.width * s)), maxOf(1, Math.round(b.height * s)), true) }) { r -> r.getOrNull()?.let { picture.setImageBitmap(it) } }
        return line(e.title, e.note, picture) { startActivity(Intent(this, FilmActivity::class.java).putExtra("file", e.file).putExtra("title", e.title)) }
    }
    private fun line(title: String, note: String, picture: ImageView?, tap: () -> Unit) = row().apply {
        picture?.let { addView(it.round(10).at(dp(88), dp(60), right = 14)) }
        addView(column(text(title, 17f, bold = true)).apply { if (note.isNotEmpty()) addView(text(note, 14f, R.color.soft).at(top = 2)) }.at(0, weight = 1f))
        minimumHeight = dp(76); setPadding(dp(12), dp(8), dp(12), dp(8)); setOnClickListener { tap() }
        background = android.graphics.drawable.RippleDrawable(android.content.res.ColorStateList.valueOf(0x22808080), shape(getColor(R.color.card), 16), null)
    }.at(bottom = 8)
}
