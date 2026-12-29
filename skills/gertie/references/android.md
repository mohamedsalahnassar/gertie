# Films in an Android app

Android 7 (API 24) and later. It brings `androidx.media3:media3-exoplayer` with it and nothing else.

```kts
// settings.gradle.kts
dependencyResolutionManagement { repositories { google(); mavenCentral(); maven("https://jitpack.io") } }

// build.gradle.kts of the app
dependencies { implementation("com.github.mohamedsalahnassar:gertie:2.0.0") }
android { androidResources { noCompress += "mp4" } }     // an mp4 is compressed already
```

Put the mp4 into `src/main/assets` or `res/raw`, or load it from a server.

## Compose

```kotlin
@Composable
fun Sending(sent: Boolean, close: () -> Unit, modifier: Modifier = Modifier) {
    val context = LocalContext.current
    val film by produceState<GertieFilm?>(null) {
        value = withContext(Dispatchers.IO) { runCatching { GertieFilm.open(context.assets.open("send.mp4")) }.getOrNull() }
    }
    val done by rememberUpdatedState(close)
    AndroidView(
        factory = { GertieView(it).apply { onEnd = { name -> if (name == "done") done() } } },
        modifier = modifier.size(200.dp),
        onRelease = { it.film = null },
        update = { it.show(film, if (sent) "done" else "work") },
    )
}
```

`show` may be called as often as you like and only does something when a value is another one. It goes to the new timeline as soon as the clip that is playing has ended.

`show` compares with what you asked for last, not with where the film is. If the file goes on by itself (`"tap": ["wave", { "go": "rest" }]`), another `"tap"` changes nothing. **To play the same once more, count `replay` up**:

```kotlin
@Composable
fun Mascot(film: GertieFilm?) {
    var taps by remember { mutableIntStateOf(0) }
    AndroidView(
        factory = { GertieView(it) },
        modifier = Modifier.size(180.dp).clickable(onClickLabel = "Wave to the crab") { taps++ },
        onRelease = { it.film = null },
        update = { it.show(film, if (taps == 0) "main" else "tap", taps) },
    )
}
```

## Views

```xml
<dev.gertie.GertieView android:id="@+id/film" android:layout_width="200dp" android:layout_height="wrap_content" />
```

```kotlin
class UploadActivity : Activity() {
    private lateinit var view: GertieView

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        view = GertieView(this); setContentView(view)
        view.onEnd = { name -> if (name == "done") finish() }
        view.onError = { e -> Log.w("film", e) }                       // the still picture stays on the screen
        thread {                                                       // opening takes a moment: not on the main thread
            val film = runCatching { GertieFilm.open(assets.open("send.mp4")) }.getOrNull() ?: return@thread
            runOnUiThread { view.film = film; view.play("work") }
        }
    }
    fun uploaded() { view.play("done") }
}
```

| | |
|---|---|
| `film` | Another one swaps it and starts with `main`. The picture of the old one stays until the new one is ready, unless the view is out of sight. `null` takes the film and its picture away at once, but if you set the next film in the same turn of the main thread, the old picture stays as with a swap |
| `play(name, now = false)` | Another timeline. `false` as an answer: there is no film, or it has none of this name |
| `show(film, timeline, replay, now)` | Both in one, for Compose and lists. A new film starts at once with `timeline`, or with `main` if it has none of that name |
| `onTimeline` `onClip` `onCue` `onEnd` `onError` | All are called on the main thread, and never before the call that caused them has returned |
| `timeline` | What is playing, or played last |
| `fit` | `CROP` fills the view, `INSIDE` shows all of the film, `STRETCH` bends it |
| `isActive` | `false` while something covers the film |
| `release()` | Gives the decoder back at once, for example before the app plays a video of its own. The picture stays, and the film goes on from there later |
| `readings` | Which decoder, time to the first picture, pictures drawn and dropped, longest waits |

With `wrap_content` for one side the view takes the shape of the film. For both sides it also takes its size: three pixels of the film are one dp.

`GertieFilm.open` takes a file, a stream or a `ByteArray`, and not on the main thread. It throws a `GertieException` when the file is damaged, was made for a newer version, or names frames that are not there. `message` says why in a plain English sentence, for logs. **Set only what was opened**, and the old film stays when the new one is bad. `film.timelines` lists what it can play. `film.still(name)` is the picture that stands for a timeline when nothing moves, as a `Bitmap`; it throws a `GertieException` if the film has none of this name, and takes a moment too. `film.ink` is `LIGHT` or `DARK`, the colour of text that can be read on the film. For films with clear parts under the text, the background of the app decides.

## From a server

```kotlin
fun header(context: Context, url: String, sum: String): GertieFilm =       // on a thread of your own
    GertieCache(context).film(URL(url), sum)                               // from the phone if it is there, else from the server
```

The checksum should come with your configuration, over https. It decides which file is accepted. `films/films.json` has it for every film. The cache keeps the last three films and takes files up to 12 MB; `GertieCache(folder, keep, most)` has other limits. `film(sha256)` never asks the network, so at the next start the film is there at once. The app needs the permission `INTERNET`.

## By itself

- It rests when it is not visible, scrolled away, or the app is in the background, and goes on where it was. You need not call anything in `onStart` or `onStop`. After five seconds it gives its decoder back. That something covers it, such as a sheet, it cannot know: tell it with `isActive`.
- When **animations are switched off**, and in **battery saver**, nothing moves. A still picture stands for each timeline, and the cues and the end are reported at once, so an app that waits for `done` goes on. Do not count on seconds having passed. If you answer such a report with a `play`, from inside the callback or up to 0.1 seconds after it (Compose passes changes on that late), the next cues and the next end are held back for as long as the timeline would have taken, at least 1 second.
- If the video chip cannot follow a film, it goes on with Android's own decoder.
- It is hidden from TalkBack. Say in the app what the film shows.

## Worth knowing

- **`now`** cuts at once. Without it the answer takes as long as the rest of the clip.
- **Every film that moves needs a video decoder of its own**, and phones have few. Four at once ran well on the Android emulator, eight at once crashed it. In a list let only one or two play, and keep the others still with `isActive`: they show their first picture.
- Look at `readings.dropped` and `readings.decoder` on the oldest phone that you support, in a release build. The emulator shows whether it works, not how fast it is.
- On the emulator image of Android 17 (arm64, December 2026) the decoder `c2.goldfish` fails with every video in an app with `targetSdk = 37`: the system denies it a shared memory. The same app with 36 works. Where a decoder fails, `readings.decoder` says `c2.android.avc.decoder`, and the processor does the work. We do not know of a phone that does this, but look at that line when you test yours.

**Nothing on the screen?** The film is `null` (print what `open` throws), or the view has no size. **Only a still?** Animations are switched off, battery saver is on, or `isActive` is false. **`play` does nothing?** It returned `false`: there is no film yet, or look at `film.timelines`.
