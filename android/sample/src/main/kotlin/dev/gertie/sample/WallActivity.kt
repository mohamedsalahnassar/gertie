package dev.gertie.sample

import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.BaseAdapter
import android.widget.FrameLayout
import android.widget.GridView
import android.widget.ImageView
import dev.gertie.GertieFilm
import dev.gertie.GertieView

/** Many films in a list that uses its cells again. Phones have few video decoders, so the four that are seen best play, and the others show their poster */
class WallActivity : Screen() {
    private val films = ArrayList<GertieFilm>()
    private val cells = object : BaseAdapter() {
        override fun getCount() = if (films.isEmpty()) 0 else maxOf(24, films.size)
        override fun getItem(i: Int) = films[i % films.size]
        override fun getItemId(i: Int) = i.toLong()
        override fun getView(i: Int, old: View?, parent: ViewGroup): View {
            val cell = old as? FrameLayout ?: FrameLayout(this@WallActivity).round(16).apply { layoutParams = android.widget.AbsListView.LayoutParams(-1, dp(120)); addView(GertieView(context).apply { fit = GertieView.Fit.INSIDE }, FrameLayout.LayoutParams(-1, -1, Gravity.CENTER)); addView(ImageView(context).apply { scaleType = ImageView.ScaleType.FIT_CENTER }) }
            cell.background = Ground.entries[i / 2 % 4].drawable(dp(10)); (cell.getChildAt(1) as ImageView).setImageBitmap(getItem(i).poster); (cell.getChildAt(0) as GertieView).apply { film = getItem(i) }; plays(cell, false); return cell
        }
    }
    private fun plays(cell: ViewGroup, yes: Boolean) { val v = cell.getChildAt(0) as GertieView; if (!yes) { v.isActive = false; v.release() }; v.visibility = if (yes) View.VISIBLE else View.INVISIBLE; cell.getChildAt(1).visibility = if (yes) View.INVISIBLE else View.VISIBLE; if (yes) v.isActive = true }
    private lateinit var grid: GridView; private var moves = false
    private val choose = Runnable {
        if (moves) return@Runnable
        fun seen(c: View) = minOf(c.bottom, grid.height) - maxOf(c.top, 0)
        val all = List(grid.childCount) { grid.getChildAt(it) as ViewGroup }.map { it to it.getChildAt(0) as GertieView }
        val best = all.sortedWith(compareBy({ -seen(it.first) }, { !it.second.isActive })).take(4).map { it.first }
        for ((c, v) in all) if (v.isActive != c in best) plays(c, c in best)
    }
    override fun onCreate(state: Bundle?) {
        super.onCreate(state); grid = GridView(this).apply { numColumns = 2; horizontalSpacing = dp(12); verticalSpacing = dp(12); setPadding(dp(16), dp(8), dp(16), dp(24)); clipToPadding = false; isVerticalScrollBarEnabled = false; selector = android.graphics.drawable.ColorDrawable(0); adapter = cells
            setOnScrollListener(object : android.widget.AbsListView.OnScrollListener {
                override fun onScrollStateChanged(l: android.widget.AbsListView, s: Int) { moves = s != android.widget.AbsListView.OnScrollListener.SCROLL_STATE_IDLE; look() }
                override fun onScroll(l: android.widget.AbsListView, first: Int, n: Int, all: Int) = look()
                private fun look() { removeCallbacks(choose); post(choose) }
            }) }; show("All at once", grid)
        val all = Entry.films(this); for (e in all) Opener.open(this, e.file) { r -> r.getOrNull()?.let { films += it }; if (e === all.last()) cells.notifyDataSetChanged() }
    }
}
