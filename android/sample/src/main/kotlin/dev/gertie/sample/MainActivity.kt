package dev.gertie.sample

import android.app.Activity
import android.graphics.Color
import android.graphics.drawable.Drawable
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.util.Log
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.WindowInsets
import android.widget.FrameLayout
import android.widget.HorizontalScrollView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import dev.gertie.GertieFilm
import dev.gertie.GertieTag
import dev.gertie.GertieView
import java.io.File
import java.util.concurrent.Executors

/** One screen: a film at the top of a page that scrolls, on a background of your choice. */
@Suppress("DEPRECATION") class MainActivity : Activity() {
    private val films = listOf("gertie" to "Gertie", "koi" to "Koi", "rain-evening" to "Rain", "rain-dawn" to "Rain, dawn", "glass" to "Lenses", "plain" to "Plain video", "newer" to "Newer version", "cut-off" to "Damaged file", null to "Off")
    private val grounds = listOf("Dark" to intArrayOf(0xFF181818.toInt(), 0xFF181818.toInt()), "White" to intArrayOf(Color.WHITE, Color.WHITE), "Blue" to intArrayOf(0xFF123A7A.toInt(), 0xFF4C86E0.toInt()), "Plum" to intArrayOf(0xFF5B2A86.toInt(), 0xFFE07A5F.toInt()))
    private val work = Executors.newSingleThreadExecutor()
    private lateinit var film: GertieView; private lateinit var page: LinearLayout; private lateinit var title: TextView; private lateinit var say: TextView; private lateinit var scroll: ScrollView
    private var ground = 0; private var note = ""; private var asked = 0
    private val tick = object : Runnable { override fun run() { report(); say.postDelayed(this, 500) } }

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        film = GertieView(this).apply { onError = { note = "cannot be played: ${it.message}" } }
        title = text(26f).apply { this.text = "Good morning"; setPadding(dp(20), dp(8), dp(20), 0) }
        val top = FrameLayout(this).apply { addView(film, FrameLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT)); addView(title); minimumHeight = dp(120) }
        page = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; addView(top) }
        repeat(12) { page.addView(View(this).apply { background = shape(0x38808692, 12f) }, LinearLayout.LayoutParams(MATCH_PARENT, dp(64)).apply { setMargins(dp(16), dp(6), dp(16), dp(6)) }) }
        // scrolled away: the film rests
        scroll = ScrollView(this).apply { addView(page); isVerticalScrollBarEnabled = false; setOnScrollChangeListener { _, _, y, _, _ -> film.isActive = y < film.height } }
        say = text(12f).apply { setTextColor(Color.LTGRAY); setPadding(dp(16), dp(10), dp(16), dp(4)); minLines = 4 }
        val panel = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setBackgroundColor(0xFF101114.toInt()); addView(say); addView(row(films.map { it.second }) { show(films[it].first) }); addView(row(grounds.map { it.first }) { paint(it) }) }
        val all = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; addView(scroll, LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f)); addView(panel) }
        all.setOnApplyWindowInsetsListener { _, i ->
            val (t, b) = if (android.os.Build.VERSION.SDK_INT >= 30) i.getInsets(WindowInsets.Type.systemBars()).let { it.top to it.bottom } else i.systemWindowInsetTop to i.systemWindowInsetBottom
            title.setPadding(dp(20), t + dp(8), dp(20), 0); panel.setPadding(0, 0, 0, b + dp(8)); i
        }
        setContentView(all); paint(0); show("gertie")
    }
    override fun onStart() { super.onStart(); film.isActive = scroll.scrollY < maxOf(1, film.height); say.post(tick) }
    override fun onStop() { film.isActive = false; say.removeCallbacks(tick); super.onStop() }
    override fun onDestroy() { work.shutdown(); super.onDestroy() }

    // a film is opened away from the main thread. If it is not good, the one on the screen stays
    private fun show(name: String?) {
        val me = ++asked; note = ""
        if (name == null) { film.film = null; ink(); return }
        work.execute {
            val r = runCatching { val f = File(cacheDir, "$name.mp4"); assets.open("$name.mp4").use { i -> f.outputStream().use { i.copyTo(it) } }; GertieFilm.open(f) }
            runOnUiThread { if (me == asked) r.onSuccess { film.film = it; ink() }.onFailure { note = "$name was refused: ${it.message}. The film before stays" } }
        }
    }
    private fun paint(i: Int) { ground = i; scroll.background = GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM, grounds[i].second); ink() }
    /** Text on a film without see-through parts takes the colour the film asks for. On the others it follows the app */
    private fun ink() {
        val f = film.film; val solid = f != null && Color.alpha(f.poster.getPixel(4, 4)) > 128; val light = if (solid) f!!.ink == GertieTag.Ink.LIGHT else ground != 1
        title.setTextColor(if (light) Color.WHITE else 0xFF14181F.toInt()); window.decorView.systemUiVisibility = if (light) 0 else View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR
    }
    private fun report() {
        val f = film.film; val t = f?.tag; val r = film.readings
        val s = when { f == null -> "No film"; t == null -> "${f.file.name}: no tag, a plain video. All of it repeats"
            else -> "${f.file.name}: tag found. " + (t.intro?.let { "Once ${it.first} to ${it.last}. " } ?: "") + (t.loop?.let { "Repeats ${it.first} to ${it.last}" } ?: "Stays on the last picture") } +
            "\n${r.drawn} pictures, ${r.rounds} rounds, ${r.dropped} skipped, first after ${r.firstPictureMs} ms\nlongest wait ${"%.0f".format(r.longestWaitMs)} ms, at the join ${"%.0f".format(r.longestWaitAtJoinMs)} ms, ${r.decoder}" + if (note.isEmpty()) "" else "\n$note"
        say.text = s; Log.i("GertieSample", s.replace('\n', ' '))
    }

    private fun dp(v: Int) = (v * resources.displayMetrics.density).toInt()
    private fun text(size: Float) = TextView(this).apply { textSize = size }
    private fun shape(c: Int, r: Float): Drawable = GradientDrawable().apply { setColor(c); cornerRadius = r * resources.displayMetrics.density }
    private fun row(names: List<String>, tap: (Int) -> Unit) = HorizontalScrollView(this).apply {
        isHorizontalScrollBarEnabled = false
        addView(LinearLayout(context).apply { setPadding(dp(12), 0, dp(12), 0); names.forEachIndexed { i, n -> addView(text(14f).apply { text = n; gravity = Gravity.CENTER; setTextColor(Color.WHITE); background = shape(0xFF2A2D33.toInt(), 10f); setPadding(dp(14), 0, dp(14), 0); setOnClickListener { tap(i) } }, LinearLayout.LayoutParams(WRAP_CONTENT, dp(48)).apply { setMargins(dp(4), dp(4), dp(4), dp(4)) }) } })
    }
}
