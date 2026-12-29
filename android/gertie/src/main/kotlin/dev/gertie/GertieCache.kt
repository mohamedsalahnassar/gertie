package dev.gertie

import android.content.Context
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest

/**
 * Fetches films and keeps the last ones on the device. A file only gets in when its checksum is as announced and a picture came out of it.
 * All calls take time: use them on a thread of your own, one at a time.
 */
class GertieCache @JvmOverloads constructor(private val folder: File, /** How many films stay on the device */ private val keep: Int = 3, /** The largest file taken, in bytes */ private val most: Long = 12_000_000) {
    constructor(context: Context) : this(File(context.cacheDir, "gertie"))

    init { folder.mkdirs() }

    /** [sha256]: the checksum in small letters. It should come from a place you trust, over https, because it decides which file is accepted. */
    @Synchronized fun film(url: URL, sha256: String): GertieFilm {
        runCatching { return film(sha256) }
        val part = File(folder, "$sha256.part"); val file = path(sha256); val sum = MessageDigest.getInstance("SHA-256"); var n = 0L
        try {
            val c = url.openConnection() as HttpURLConnection; c.connectTimeout = 10_000; c.readTimeout = 20_000
            if (c.responseCode !in 200..299) throw GertieException("the server answered ${c.responseCode}")
            c.inputStream.use { i -> part.outputStream().use { o -> val b = ByteArray(65_536); while (true) { val r = i.read(b); if (r < 0) break; n += r; if (n > most) throw GertieException("too large"); sum.update(b, 0, r); o.write(b, 0, r) } } }
            if (sum.digest().joinToString("") { "%02x".format(it) } != sha256) throw GertieException("wrong checksum")
            if (!part.renameTo(file)) throw GertieException("cannot be saved")
        } finally { part.delete() }
        return try { GertieFilm.open(file).also { tidy() } } catch (e: Exception) { file.delete(); throw e }
    }

    /** A film that was fetched before. Works without a connection. */
    @Synchronized fun film(sha256: String): GertieFilm { val f = path(sha256); if (!f.exists()) throw GertieException("not on this device"); f.setLastModified(System.currentTimeMillis()); return GertieFilm.open(f) }

    private fun path(sha: String): File { if (!Regex("[0-9a-f]{64}").matches(sha)) throw GertieException("no checksum"); return File(folder, "$sha.mp4") }
    private fun tidy() { folder.listFiles()?.filter { it.extension == "mp4" }?.sortedByDescending { it.lastModified() }?.drop(keep)?.forEach { it.delete() } }
}
