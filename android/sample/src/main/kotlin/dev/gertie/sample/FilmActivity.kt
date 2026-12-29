package dev.gertie.sample

import android.os.Bundle
import android.os.SystemClock
import android.util.Log
import android.graphics.Typeface
import android.view.Gravity
import android.widget.FrameLayout
import android.widget.HorizontalScrollView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.Switch
import android.widget.TextView
import dev.gertie.GertieFilm
import dev.gertie.GertieView

/** One film: a button for each timeline it holds, and what it reports while it plays */
class FilmActivity : Screen() {
    private lateinit var view: GertieView; private lateinit var stage: FrameLayout; private lateinit var running: TextView; private lateinit var reports: TextView; private lateinit var numbers: TextView; private lateinit var buttons: LinearLayout; private lateinit var now: Switch
    private var began = 0L; private var clip = ""; private val heard = ArrayDeque<String>(); private val names = HashMap<String, TextView>()
    private val count = object : Runnable { override fun run() { val r = view.readings; val s = "${r.drawn} pictures drawn, ${r.dropped} left out, the first after ${r.firstPictureMs} ms\n${r.decoder}"; numbers.text = s; Log.i("GertieSample", s.replace('\n', ' ')); numbers.postDelayed(this, 1000) } }

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        view = GertieView(this).apply {
            onTimeline = { note("timeline", it); clip = ""; mark() }; onClip = { note("clip", it); clip = it; mark() }; onCue = { note("cue", it) }; onEnd = { note("end", it) }
            onError = { refused(it) }
        }
        stage = FrameLayout(this).apply { minimumHeight = dp(200); addView(view, FrameLayout.LayoutParams(-1, -2, Gravity.CENTER)) }
        val grounds = row(); val all = Ground.entries.map { g -> button(g.title) { }.apply { textSize = 14f; setPadding(0, 0, 0, 0) } }
        fun paint(i: Int) { stage.background = Ground.entries[i].drawable(dp(14)); all.forEachIndexed { k, b -> b.choose(k == i) } }
        all.forEachIndexed { i, b -> b.setOnClickListener { paint(i) }; grounds.addView(b.at(0, weight = 1f, left = if (i == 0) 0 else 6)) }; paint(0)
        running = text("", 14f, R.color.soft).apply { typeface = Typeface.MONOSPACE }; reports = text("", 13f).apply { typeface = Typeface.MONOSPACE; setLineSpacing(0f, 1.25f); minLines = 10; setTextIsSelectable(true) }; numbers = text("", 12f, R.color.soft)
        now = Switch(this).apply { text = "At once "; textSize = 15f; minHeight = dp(48) }; buttons = row()
        val page = column(stage.round(20).at(top = 8), grounds.at(top = 12),
            row(text("Timelines", 18f, bold = true).at(0, weight = 1f), now).at(top = 16), HorizontalScrollView(this).apply { isHorizontalScrollBarEnabled = false; addView(buttons) }.at(top = 4),
            row(text("Reports", 18f, bold = true).at(0, weight = 1f), running).at(top = 24, bottom = 8), reports, numbers.at(top = 16)).apply { setPadding(dp(20), 0, dp(20), dp(24)) }
        val scroll = ScrollView(this).apply { isVerticalScrollBarEnabled = false; addView(page) }
        show(intent.getStringExtra("title") ?: "Film", scroll)
        Opener.open(this, intent.getStringExtra("file") ?: "") { r -> if (!isDestroyed) r.onSuccess(::play).onFailure(::refused) }
    }
    override fun onStart() { super.onStart(); numbers.post(count) }
    override fun onStop() { numbers.removeCallbacks(count); super.onStop() }

    private fun play(f: GertieFilm) {
        // as wide as the stage, but an upright film must leave room for the buttons
        val most = dp(420); val wide = resources.displayMetrics.widthPixels - dp(40); if (wide.toLong() * f.poster.height / f.poster.width > most) view.layoutParams = FrameLayout.LayoutParams(-2, most, Gravity.CENTER)
        for (n in listOf("main") + (f.timelines - "main").sorted()) buttons.addView(button(n) { view.play(n, now.isChecked) }.also { names[n] = it }.at(-2, right = 8)); began = SystemClock.elapsedRealtime(); view.film = f; mark()
    }
    private fun refused(e: Throwable) { if (view.film == null) (stage.parent as LinearLayout).let { p -> for (i in 2 until p.childCount) p.getChildAt(i).visibility = android.view.View.GONE }; stage.addView(text("Refused: ${e.message}", 15f).apply { background = shape(getColor(R.color.card), 12); setPadding(dp(16), dp(12), dp(16), dp(12)) }, FrameLayout.LayoutParams(-2, -2, Gravity.CENTER)) }
    private fun mark() { running.text = listOf(view.timeline, clip).filter { it.isNotEmpty() }.joinToString(" · "); for ((n, b) in names) b.choose(n == view.timeline) }
    private fun note(kind: String, name: String) { heard.addFirst("%7.2f  %-9s %s".format((SystemClock.elapsedRealtime() - began) / 1000f, kind, name)); if (heard.size > 10) heard.removeLast(); reports.text = heard.joinToString("\n") }
}
