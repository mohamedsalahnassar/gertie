package dev.gertie.sample

import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.widget.FrameLayout
import android.widget.TextView
import dev.gertie.GertieFilm
import dev.gertie.GertieView
import kotlin.random.Random

/**
 * A real use. The film waits as long as the work takes, then finishes its movement and shows that it is done, and the app goes on when the film says so.
 * Some films rest in "main" and have a "work" of their own. In the others "main" is the work, and nothing is shown before it.
 */
class SendActivity : Screen() {
    private enum class Step { READY, SENDING, CLOSING, SENT }
    private lateinit var view: GertieView; private lateinit var photos: View; private lateinit var title: TextView; private lateinit var line: TextView; private lateinit var go: TextView
    private var film: GertieFilm? = null; private var step = Step.READY; private var sent = 0f; private var again = false
    private val works get() = film?.timelines?.contains("work") == true
    private val last get() = film?.timelines?.let { t -> DONE.firstOrNull { it in t } }
    private val work = object : Runnable { override fun run() { sent = minOf(1f, sent + Random.nextFloat() * .04f); if (sent < 1) { go.postDelayed(this, 60); draw() } else turn(if (last == null) Step.SENT else Step.CLOSING) } }

    override fun onCreate(state: Bundle?) {
        super.onCreate(state); view = GertieView(this).apply { fit = GertieView.Fit.INSIDE; onEnd = { if (it == last) turn(Step.SENT) }; onError = { if (step == Step.CLOSING) turn(Step.SENT) } }
        photos = FrameLayout(this).apply { listOf(-9f to 0xFF299E8F, 5f to 0xFFFFC945, -2f to 0xFFF25945).forEachIndexed { i, (turned, c) -> addView(View(context).apply { background = shape(c.toInt(), 14).apply { setStroke(dp(5), 0xFFFFFFFF.toInt()) }; elevation = dp(3).toFloat(); rotation = turned }, FrameLayout.LayoutParams(dp(116), dp(148), Gravity.CENTER).apply { leftMargin = dp((i - 1) * 26) }) } }
        title = text("", 26f, bold = true).apply { gravity = Gravity.CENTER }; line = text("", 16f, R.color.soft).apply { gravity = Gravity.CENTER }; go = button("") { again = again || step == Step.SENT; turn(if (step == Step.SENT) Step.READY else Step.SENDING) }
        val stage = FrameLayout(this).apply { addView(view, FrameLayout.LayoutParams(-1, -1)); addView(photos, FrameLayout.LayoutParams(-1, -1)) }
        show("Sending photos", column(View(this).at(h = 0, weight = 1f), stage.at(h = dp(240)), title.at(top = 28), line.at(top = 6), View(this).at(h = 0, weight = 1f), go.at(h = dp(56))).apply { setPadding(dp(24), 0, dp(24), dp(24)) })
        turn(Step.READY); find(Entry.films(this))
    }
    override fun onDestroy() { go.removeCallbacks(work); super.onDestroy() }

    // a film that can show the end, or else the first one
    private fun find(l: List<Entry>, first: GertieFilm? = null) { val e = l.firstOrNull(); if (e == null) { film = first; turn(step); return }; Opener.open(this, e.file) { r -> val f = r.getOrNull(); if (!isDestroyed) if (f != null && DONE.any { it in f.timelines }) { film = f; turn(step) } else find(l.drop(1), first ?: f) } }
    private fun turn(s: Step) {
        step = s; go.removeCallbacks(work); if (s == Step.READY) sent = 0f; if (s == Step.SENDING) go.post(work)
        when (s) { Step.READY -> view.show(film.takeIf { works }, if (again && film?.timelines?.contains("reset") == true) "reset" else "main"); Step.SENDING -> view.show(film, if (works) "work" else "main"); else -> view.show(film, last ?: "main") }; draw()
    }
    private fun draw() {
        photos.visibility = if (step == Step.READY && !works) View.VISIBLE else View.INVISIBLE
        title.text = when (step) { Step.READY -> "3 photos for Mia"; Step.SENT -> "They have them"; else -> "Sending" }; line.text = when (step) { Step.READY -> "12 MB in full size"; Step.SENT -> "Delivered just now"; else -> "${(sent * 3).toInt()} of 3 sent" }
        val free = step == Step.READY || step == Step.SENT; go.text = if (step == Step.SENT) "Send more" else "Send"; go.isEnabled = free; go.choose(true); go.alpha = if (free) 1f else .4f
    }
    private companion object { val DONE = listOf("done", "success", "finish") }
}
