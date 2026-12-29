# Films in an Android app

Android 7 (API 24) and later. The only dependency is `media3-exoplayer`.

```kotlin
// settings.gradle.kts
dependencyResolutionManagement { repositories { google(); mavenCentral(); maven("https://jitpack.io") } }

// build.gradle.kts of the app
dependencies { implementation("com.github.mohamedsalahnassar:gertie:1.0.0") }
```

Or take `gertie-release.aar` from the releases page and add `androidx.media3:media3-exoplayer` yourself.

## Show a film

```kotlin
val header = GertieView(context)              // or <dev.gertie.GertieView> in a layout
executor.execute {                            // opening takes a moment: not on the main thread
    val film = runCatching { GertieFilm.open(file) }.getOrNull() ?: return@execute   // bad file: keep the old film
    runOnUiThread { header.film = film }      // set another one to swap it, null to take it away
}
header.onError = { log(it) }                  // its still picture stays on the screen
```

With `wrap_content` as height it takes the shape of the film.

Compose:

```kotlin
AndroidView(factory = { GertieView(it) }, update = { it.film = film; it.isActive = active }, onRelease = { it.film = null })
```

`GertieFilm.open` throws `GertieException` when the file is damaged, was made for a newer version, or names frames that are not there. A film inside `assets` or `raw` has to be copied to a file first.

`film.ink` is `LIGHT` or `DARK`: the colour of text on the film. For films with clear parts under the text, the app's own background decides.

## From a server

```kotlin
val cache = GertieCache(context)
val film = cache.film(URL(url), sha256)       // on a thread of your own. From the server, or from the phone if it is there
```

The checksum should come with your configuration over https. It decides which file is accepted. At the next start use `cache.film(sha256)` first, so the header is there before the network is.

## By itself

It stops when it is not visible, and shows the still picture when animations are switched off and in battery saver. If the video chip cannot follow a film, it goes on with Android's own decoder. It is hidden from TalkBack.

Tell it with `isActive` what it cannot know:

```kotlin
override fun onStart() { super.onStart(); header.isActive = true }
override fun onStop() { header.isActive = false; super.onStop() }
scroll.setOnScrollChangeListener { _, _, y, _, _ -> header.isActive = y < header.height }
```

`release()` gives the decoder back at once, for example before the app plays a video of its own. Cheap phones have few of them.

## Worth knowing

- `header.readings` tells which decoder is used, how many pictures were skipped and the longest wait. Look at it on the oldest phone you support, in a release build.
- The emulator shows whether it works, not how fast it is. On the emulator image of Android 17 (arm64, December 2026) the decoder `c2.goldfish` fails with every video in an app with `targetSdk = 37`: the system denies it a shared memory. The same app with 36 works. Where a decoder fails, `readings.decoder` says `c2.android.avc.decoder` and the processor does the work. We do not know of a phone that does this, but look at that line when you test yours.
- Keep the mp4 files uncompressed in the package: `androidResources { noCompress += "mp4" }`.
