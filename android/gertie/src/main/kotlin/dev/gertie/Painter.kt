package dev.gertie

import android.graphics.SurfaceTexture
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.GLES11Ext
import android.opengl.GLES20
import android.os.Handler
import android.os.HandlerThread
import android.os.SystemClock
import android.view.Surface
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.CountDownLatch

/**
 * Takes the decoder's pictures and draws their colours as solid as their mask says, on a thread of its own.
 * The shader is fixed and part of the app: a film only ever brings pictures.
 */
internal class Painter(private val out: SurfaceTexture, private var w: Int, private var h: Int, private val film: GertieFilm, private val r: GertieView.Readings, private val first: (Painter) -> Unit) {
    private val thread = HandlerThread("gertie").apply { start() }
    private val run = Handler(thread.looper)
    private lateinit var from: SurfaceTexture
    lateinit var input: Surface; private set
    /** When the last round began */
    @Volatile var joined = 0L
    private var display = EGL14.EGL_NO_DISPLAY; private var context = EGL14.EGL_NO_CONTEXT; private var surface = EGL14.EGL_NO_SURFACE
    private var program = 0; private val m = FloatArray(16); private var shown = false; private var last = 0L; private var closed = false

    init { val ready = CountDownLatch(1); var bad: Throwable? = null; run.post { try { open() } catch (t: Throwable) { bad = t }; ready.countDown() }; ready.await(); bad?.let { close(); throw GertieException("no drawing surface: ${it.message}") } }

    fun resize(a: Int, b: Int) { run.post { w = a; h = b } }

    private fun open() {
        display = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY); EGL14.eglInitialize(display, null, 0, null, 0)
        val c = arrayOfNulls<EGLConfig>(1); val n = IntArray(1)
        EGL14.eglChooseConfig(display, intArrayOf(EGL14.EGL_RED_SIZE, 8, EGL14.EGL_GREEN_SIZE, 8, EGL14.EGL_BLUE_SIZE, 8, EGL14.EGL_ALPHA_SIZE, 8, EGL14.EGL_RENDERABLE_TYPE, EGL14.EGL_OPENGL_ES2_BIT, EGL14.EGL_NONE), 0, c, 0, 1, n, 0)
        context = EGL14.eglCreateContext(display, c[0], EGL14.EGL_NO_CONTEXT, intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 2, EGL14.EGL_NONE), 0)
        surface = EGL14.eglCreateWindowSurface(display, c[0], out, intArrayOf(EGL14.EGL_NONE), 0)
        check(EGL14.eglMakeCurrent(display, surface, surface, context)) { "EGL ${EGL14.eglGetError()}" }
        program = GLES20.glCreateProgram()
        for ((t, s) in listOf(GLES20.GL_VERTEX_SHADER to VERTEX, GLES20.GL_FRAGMENT_SHADER to FRAGMENT)) { val x = GLES20.glCreateShader(t); GLES20.glShaderSource(x, s); GLES20.glCompileShader(x); GLES20.glAttachShader(program, x) }
        GLES20.glLinkProgram(program); val ok = IntArray(1); GLES20.glGetProgramiv(program, GLES20.GL_LINK_STATUS, ok, 0); check(ok[0] == 1) { GLES20.glGetProgramInfoLog(program) }
        val id = IntArray(1); GLES20.glGenTextures(1, id, 0); GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, id[0])
        for (p in listOf(GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_TEXTURE_MAG_FILTER)) GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, p, GLES20.GL_LINEAR)
        from = SurfaceTexture(id[0]); from.setOnFrameAvailableListener({ draw() }, run); input = Surface(from)
    }

    private fun draw() {
        if (closed) return; from.updateTexImage(); from.getTransformMatrix(m)
        val vw = film.width.toFloat(); val vh = film.height.toFloat(); val k = film.tag?.mask; val c = film.tag?.color ?: GertieRect(0, 0, film.width, film.height)
        GLES20.glViewport(0, 0, w, h); GLES20.glClearColor(0f, 0f, 0f, 0f); GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT); GLES20.glUseProgram(program)
        fun at(n: String) = GLES20.glGetUniformLocation(program, n)
        fun part(n: String, p: GertieRect?) { if (p == null) GLES20.glUniform4f(at(n), 0f, 0f, 1f, 1f) else GLES20.glUniform4f(at(n), p.x / vw, p.y / vh, p.width / vw, p.height / vh) }
        GLES20.glUniformMatrix4fv(at("m"), 1, false, m, 0); part("c", c); part("k", k)
        GLES20.glUniform3f(at("half_px"), .5f / vw, .5f / vh, if (k == null) 0f else 1f)
        val shape = c.width.toFloat() / c.height * h / w // fill the view, cut off what is too much
        GLES20.glUniform2f(at("cut"), if (shape > 1) 1 / shape else 1f, if (shape < 1) shape else 1f)
        val p = GLES20.glGetAttribLocation(program, "at"); GLES20.glEnableVertexAttribArray(p); GLES20.glVertexAttribPointer(p, 2, GLES20.GL_FLOAT, false, 0, CORNERS); GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
        EGL14.eglSwapBuffers(display, surface)
        val now = SystemClock.elapsedRealtimeNanos()
        if (last > 0) { val wait = (now - last) / 1e6f; if (r.drawn > 30 && wait < 2000) { if (joined > 0 && now - joined < 500_000_000L) r.longestWaitAtJoinMs = maxOf(r.longestWaitAtJoinMs, wait) else r.longestWaitMs = maxOf(r.longestWaitMs, wait) } }
        last = now; r.drawn++
        if (!shown) { shown = true; first(this) }
    }

    fun close() {
        run.post { closed = true; if (::input.isInitialized) { input.release(); from.release() }; EGL14.eglMakeCurrent(display, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT); EGL14.eglDestroySurface(display, surface); EGL14.eglDestroyContext(display, context); EGL14.eglReleaseThread(); thread.quitSafely() }
        thread.join(500)
    }

    private companion object {
        val CORNERS: java.nio.FloatBuffer = ByteBuffer.allocateDirect(32).order(ByteOrder.nativeOrder()).asFloatBuffer().apply { put(floatArrayOf(-1f, 1f, 1f, 1f, -1f, -1f, 1f, -1f)); position(0) }
        const val VERTEX = "attribute vec2 at; varying highp vec2 p; uniform vec2 cut; void main() { p = vec2(at.x, -at.y) * cut * .5 + .5; gl_Position = vec4(at, 0., 1.); }"
        // c and k: corner and size of the colours and the mask, 0 to 1. Half a pixel is kept from their edges, so that they do not run into each other
        const val FRAGMENT = """#extension GL_OES_EGL_image_external : require
precision highp float; varying highp vec2 p; uniform samplerExternalOES v; uniform mat4 m; uniform vec4 c, k; uniform vec3 half_px;
vec3 at(vec4 r) { vec2 q = clamp(r.xy + p * r.zw, r.xy + half_px.xy, r.xy + r.zw - half_px.xy); return texture2D(v, (m * vec4(q.x, 1. - q.y, 0., 1.)).xy).rgb; }
void main() { vec3 rgb = at(c); float a = half_px.z > .5 ? clamp((at(k).g - .01) / .98, 0., 1.) : 1.; gl_FragColor = vec4(rgb * a, a); }"""
    }
}
