package dev.gertie.sample

import android.app.Activity
import android.content.res.ColorStateList
import android.graphics.Bitmap
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Outline
import android.graphics.Paint
import android.graphics.Shader
import android.graphics.Typeface
import android.graphics.drawable.ColorDrawable
import android.graphics.drawable.Drawable
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.RippleDrawable
import android.graphics.drawable.ShapeDrawable
import android.graphics.drawable.shapes.RectShape
import android.os.Build
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.ViewOutlineProvider
import android.view.WindowInsets
import android.widget.LinearLayout
import android.widget.TextView

/** What all screens share: colours, text, buttons and room for the system bars */
abstract class Screen : Activity() {
    fun dp(v: Int) = Math.round(v * resources.displayMetrics.density)
    fun text(s: String, size: Float = 16f, color: Int = R.color.ink, bold: Boolean = false) = TextView(this).apply { text = s; textSize = size; setTextColor(getColor(color)); if (bold) typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL) }
    fun column(vararg v: View) = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; v.forEach { addView(it) } }
    fun row(vararg v: View) = LinearLayout(this).apply { gravity = Gravity.CENTER_VERTICAL; v.forEach { addView(it) } }
    fun shape(color: Int, corner: Int) = GradientDrawable().apply { setColor(color); cornerRadius = dp(corner).toFloat() }
    fun <V : View> V.at(w: Int = MATCH_PARENT, h: Int = WRAP_CONTENT, weight: Float = 0f, left: Int = 0, top: Int = 0, right: Int = 0, bottom: Int = 0) = apply { layoutParams = LinearLayout.LayoutParams(w, h, weight).apply { setMargins(dp(left), dp(top), dp(right), dp(bottom)) } }
    fun <V : View> V.round(corner: Int) = apply { clipToOutline = true; outlineProvider = object : ViewOutlineProvider() { override fun getOutline(v: View, o: Outline) = o.setRoundRect(0, 0, v.width, v.height, dp(corner).toFloat()) } }

    fun button(name: String, tap: () -> Unit) = text(name, 15f, bold = true).apply { gravity = Gravity.CENTER; minHeight = dp(48); setPadding(dp(18), 0, dp(18), 0); setOnClickListener { tap() }; choose(false) }
    fun TextView.choose(on: Boolean) { isSelected = on; setTextColor(getColor(if (on) R.color.onAccent else R.color.ink)); background = RippleDrawable(ColorStateList.valueOf(0x33808080), shape(getColor(if (on) R.color.accent else R.color.card), 14), null) }

    /** The page with its title. Below the title, [body] gets the rest */
    fun show(title: String, body: View, back: Boolean = true) {
        val head = if (back) row(text("\u2190", 24f).apply { gravity = Gravity.CENTER; contentDescription = "Back"; setOnClickListener { finish() }; background = RippleDrawable(ColorStateList.valueOf(0x33808080), null, null) }.at(dp(48), dp(48)), text(title, 20f, bold = true).at(0, weight = 1f, left = 4)).apply { setPadding(dp(8), dp(4), dp(20), dp(4)) }
            else text(title, 34f, bold = true).apply { setPadding(dp(20), dp(20), dp(20), dp(8)) }
        val all = column(head, body.at(h = 0, weight = 1f))
        all.setOnApplyWindowInsetsListener { v, i -> if (Build.VERSION.SDK_INT >= 30) i.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout()).let { v.setPadding(it.left, it.top, it.right, it.bottom) } else @Suppress("DEPRECATION") v.setPadding(i.systemWindowInsetLeft, i.systemWindowInsetTop, i.systemWindowInsetRight, i.systemWindowInsetBottom); i }
        setContentView(all)
    }
}

/** What lies behind a film, to see where it is clear */
enum class Ground(val title: String) {
    CHECKS("Checks"), WHITE("White"), NIGHT("Night"), STRIPES("Stripes");
    fun drawable(cell: Int): Drawable = when (this) {
        WHITE -> ColorDrawable(Color.WHITE)
        NIGHT -> ColorDrawable(0xFF0D0F1A.toInt())
        CHECKS -> tiles(cell * 2, cell * 2) { c, p -> c.drawColor(0xFFEDEDED.toInt()); p.color = 0xFFCCCCCC.toInt(); val s = cell.toFloat(); c.drawRect(0f, 0f, s, s, p); c.drawRect(s, s, 2 * s, 2 * s, p) }
        STRIPES -> tiles(cell * 9, 1) { c, p -> listOf(0xFFF25945, 0xFFFFC945, 0xFF299E8F).forEachIndexed { i, x -> p.color = x.toInt(); c.drawRect(i * cell * 3f, 0f, (i + 1) * cell * 3f, 1f, p) } }
    }
    private fun tiles(w: Int, h: Int, draw: (Canvas, Paint) -> Unit): Drawable { val b = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888); draw(Canvas(b), Paint()); return ShapeDrawable(RectShape()).apply { paint.shader = BitmapShader(b, Shader.TileMode.REPEAT, Shader.TileMode.REPEAT) } }
}
