package dev.gertie

import android.content.Context
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest

/**
 * Fetches films and keeps the last ones on the device. A file only gets in when its checksum is as announced and a picture came out of it.
 * [keep]: how many films stay on the device. [most]: the largest file taken, in bytes.
 * All calls take time: use them on a thread of your own, one at a time.
 */
class GertieCache @JvmOverloads constructor(private val folder: File, private val keep: Int = 3, private val most: Long = 12_000_000) {
    constructor(context: Context) : this(File(context.cacheDir, "gertie"))

    /** [sha256]: the checksum in small letters. It should come from a place you trust, over https, because it decides which file is accepted. */
    @Throws(IOException::class) @Synchronized fun film(url: URL, sha256: String): GertieFilm {
        runCatching { return film(sha256) }; folder.mkdirs() // Android may have cleared it
        val part = File(folder, "$sha256.part"); val file = path(sha256); val sum = MessageDigest.getInstance("SHA-256"); var n = 0L
        try {
            val c = url.openConnection() as? HttpURLConnection ?: throw GertieException("The address of the film does not begin with http or https: $url"); c.connectTimeout = 10_000; c.readTimeout = 20_000
            if (c.responseCode !in 200..299) throw GertieException("The film could not be loaded: the server answered ${c.responseCode}.")
            c.inputStream.use { i -> part.outputStream().use { o -> val b = ByteArray(65_536); while (true) { val r = i.read(b); if (r < 0) break; n += r; if (n > most) throw GertieException("The film is larger than the $most bytes this cache takes."); sum.update(b, 0, r); o.write(b, 0, r) } } }
            if (sum.digest().joinToString("") { "%02x".format(it) } != sha256) throw GertieException("The film that was loaded has another checksum than announced, so it was thrown away.")
            if (!part.renameTo(file)) throw GertieException("The film could not be saved in $folder.")
        } finally { part.delete() }
        return try { GertieFilm.open(file).also { tidy() } } catch (e: Exception) { file.delete(); throw e }
    }

    /** A film that was fetched before. Works without a connection. */
    @Throws(IOException::class) @Synchronized fun film(sha256: String): GertieFilm { val f = path(sha256); if (!f.exists()) throw GertieException("The film with this checksum is not on this device yet."); f.setLastModified(System.currentTimeMillis()); return GertieFilm.open(f) }

    private fun path(sha: String): File { if (!Regex("[0-9a-f]{64}").matches(sha)) throw GertieException("A checksum has 64 characters, 0 to 9 and a to f. This is not one: \"${sha.take(80)}\""); return File(folder, "$sha.mp4") }
    private fun tidy() { folder.listFiles()?.filter { it.extension == "mp4" }?.sortedByDescending { it.lastModified() }?.drop(keep)?.forEach { it.delete() } }
}
