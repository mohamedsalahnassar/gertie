# Gertie

**One mp4, many clips, and a timeline inside the file.** Gertie plays animations in iOS and Android apps: with transparency, decoded by the video chip, and in the order that the file itself describes. The app only says what has happened: `play("done")`.

![The six example films, each playing by its own timelines](films/preview.webp)

A film is an ordinary mp4. One line of JSON in its comment names parts of it, the clips, and says how they play:

```json
{ "gertie": 2, "fps": 30, "color": [0, 0, 720, 720], "mask": [0, 728, 720, 360],
  "clips": { "hello": [0, 60], "idle": [60, 120], "blink": [120, 150], "wave": [150, 195], "done": [195, 270] },
  "timelines": {
    "main": ["hello", { "go": "rest" }],
    "rest": [{ "repeat": [{ "play": "idle", "times": [2, 4] }, { "pick": ["blink", "wave", { "hold": 1 }] }] }],
    "done": ["done"] },
  "cues": { "pop": [216] } }
```

It says hello. Then it rests two to four times, blinks, waves or waits, and so on, until the app asks for `done`. At frame 216 the app hears `pop`, and when `done` is over, `onEnd`.

In this repository: **a library for iOS** and **one for Android**, **a skill with which AI agents make such films**, six example films, two sample apps, and [the format](skills/gertie/references/format.md) on one page.

## What it is good for

- **One file for all states** of a thing: waiting, working, done, failed. Loaders, mascots, onboarding, splash screens, stickers, backgrounds, headers, empty states.
- **Another animation without another app version.** Order, counts, chance, waits and speed are in the file. The app knows only names.
- **Rich pictures cost no more than simple ones.** Soft light, glass, textures or a thousand parts: the phone decodes a video either way.
- **Transparency on both platforms** from one H.264 file. The app shines through.
- **Clips are repeated, not stored again.** With counts and chance, a few seconds of film go on for as long as the app needs, without the same loop over and over.

And what it is not good for:

- A film has a fixed number of pixels. Text in it cannot be translated, colours cannot be changed by the app, and nothing in it can be touched on its own.
- The app cannot move a film by hand, say with a finger or to 37 percent. It asks for timelines.
- `play` waits for the end of the clip that is playing, or cuts at once. It does not blend. So clips have to be made to join; the tool checks that.
- Each film on the screen needs a video decoder, and cheap phones have few of them.

| Rather take | when |
|---|---|
| [Lottie](https://airbnb.io/lottie/) | it is an icon or a flat drawing that must be sharp at any size, small, or coloured by the app |
| [Rive](https://rive.app) | it must follow a finger or a value, or mix movements |
| A plain video player | it plays from beginning to end, solid, perhaps with sound |
| [VAP](https://github.com/Tencent/vap), [YYEVA](https://github.com/yylive/YYEVA), [AlphaPlayer](https://github.com/bytedance/AlphaPlayer) | it is an effect that plays as a whole. They also keep the transparency in the picture. We found no timeline in the file in any of them |

## Install

**iOS 15 or later.** In Xcode add the package `https://github.com/mohamedsalahnassar/gertie`, from version 2.0.0.

**Android 7 (API 24) or later**, from [jitpack.io](https://jitpack.io), or as an aar from the [releases](https://github.com/mohamedsalahnassar/gertie/releases):

```kts
repositories { google(); mavenCentral(); maven("https://jitpack.io") }
dependencies { implementation("com.github.mohamedsalahnassar:gertie:2.0.0") }
```

## Play a film

SwiftUI:

```swift
import SwiftUI
import Gertie

struct Sending: View {
    let sent: Bool, close: () -> Void
    @State private var film: GertieFilm?

    var body: some View {
        GertieFilmView(film, timeline: sent ? "done" : "work")
            .onEnd { name in if name == "done" { close() } }
            .frame(width: 200, height: 200)
            .task { film = try? await GertieFilm.open(Bundle.main.url(forResource: "send", withExtension: "mp4")!) }
    }
}
```

UIKit:

```swift
@MainActor func add(_ url: URL, to page: UIView) async throws -> GertieView {
    let view = GertieView(frame: page.bounds); page.addSubview(view)
    view.film = try await GertieFilm.open(url)       // plays "main"
    view.onCue = { name in print("now:", name) }
    return view                                      // later: view.play("done"), or view.play("done", now: true)
}
```

Android views:

```kotlin
val view = GertieView(context)                       // or <dev.gertie.GertieView> in a layout
view.film = film                                     // from GertieFilm.open(file), opened on another thread. Plays "main"
view.onEnd = { name -> if (name == "done") close() }
view.play("done")                                    // when the clip that is playing has ended
```

Compose:

```kotlin
AndroidView({ GertieView(it) }, Modifier.size(200.dp), onRelease = { it.film = null }) { it.show(film, if (sent) "done" else "work") }
```

Both views rest while they cannot be seen. When the person has asked for less motion, or the phone saves power, a still picture stands for each timeline, and cues and ends are reported at once, so the app goes on. A damaged file is refused, and the old film stays. `GertieCache` fetches films from a server and checks their sha256.

More: [iOS](skills/gertie/references/ios.md), [Android](skills/gertie/references/android.md).

## Timelines

| Step | |
|---|---|
| `"wave"` | The clip, once |
| `{ "play": "idle", "times": 3 }` | Three times. `[2, 4]`: two to four times, by chance. `"forever"`: until the app asks for something else |
| `{ "play": "idle", "speed": 0.5 }` | Half as fast. 0.1 to 4 |
| `{ "repeat": [ ... ], "times": 2 }` | Several steps, twice. Without `times`: for ever |
| `{ "pick": [ ... ] }` | One of them by chance, never the same twice in a row |
| `{ "hold": 1.5 }` | The picture stays for 1.5 seconds. `[1, 4]`: by chance between |
| `{ "go": "rest" }` | On to another timeline |

`main` starts by itself. How long clips should be, what joins what, and plans for common uses: [timelines](skills/gertie/references/timelines.md).

## Make films with an agent

The skill leads an agent from a wish to the finished film and the code in the app. It draws films with small GLSL or canvas programs, and it makes films of videos, gifs and frames that you have.

In Claude Code:

```
/plugin marketplace add mohamedsalahnassar/gertie
/plugin install gertie@gertie
```

For Codex, Cursor and others: `npx skills add mohamedsalahnassar/gertie`, or copy the folder `skills/gertie` to where your agent looks for skills. In a clone of this repository it is there already. It needs Node 18 and ffmpeg, and Google Chrome for drawing.

Then say what you want:

> A loader for our upload screen: a paper plane that circles, and lands when the upload is done. It has to look good on white and on black.

> Here is robot.mov from our designer. The first two seconds are the entrance, then it idles, and at the end it nods. Let it nod when somebody taps on it.

> The hermit in our empty state should wave less often.

## Make films by hand

The tool is one script without packages:

```sh
gertie() { node skills/gertie/scripts/gertie.cjs "$@"; }
gertie look mascot                       # every clip and every join as one picture
gertie make mascot                       # the mp4, checked. What has not changed is not made again
gertie bring clip.mov robot --clips='{"enter":[0,60],"idle":[60,150]}'
gertie tag robot --timelines='{"main":["enter",{"play":"idle","times":"forever"}]}'
gertie info robot                        # what is in it and how it plays, in words
```

`films/index.html` plays all films in the browser, with a button for each timeline. In a new clone run `gertie page` once before you open it. [All commands](skills/gertie/references/tool.md), [how to draw](skills/gertie/references/scenes.md).

## The examples

| | | Timelines | |
|---|---|---|---|
| <img src="films/posters/mascot.png" height="96" alt=""> | **mascot**: Hermit. A mascot for an empty state or an assistant: rests, is glad about a tap, thinks, sleeps | `main` `rest` `tap` `think` `answer` `sleep` `wake` | 37 s, 2.2 MB |
| <img src="films/posters/tour.png" height="96" alt=""> | **tour**: House, boat, beach. Three pages of a first visit, forward and back | `main` `one` `two` `three` `back_two` `back_one` `at_home` `at_sea` `at_the_beach` | 22 s, 2.2 MB |
| <img src="films/posters/day.png" height="96" alt=""> | **day**: A day at the pool. A header or background from morning to night. Solid | `main` `morning` `noon` `evening` `night` `wholeDay` | 52 s, 6.2 MB |
| <img src="films/posters/send.png" height="96" alt=""> | **send**: In the hole. Something is sent: it rolls as long as it takes, then `done` or `fail` | `main` `rest` `work` `done` `fail` `reset` `back` `again` | 12 s, 1.0 MB |
| <img src="films/posters/player.png" height="96" alt=""> | **player**: A ball and seven rings. A music or focus screen: plays, slows down, comes to rest. Solid | `main` `calm` `play` `playing` `sleep` `pause` | 18 s, 3.0 MB |
| <img src="films/posters/splash.png" height="96" alt=""> | **splash**: Slats. A start screen that opens onto the app | `main` `wait` `leave` | 10.3 s, 1.2 MB |

They are drawn by [films/scenes](films/scenes) with the settings in [films/recipes.json](films/recipes.json). The two sample apps show them, every callback, and a sending screen: `ios/Sample` (`xcodegen generate`, then open it in Xcode) and the module `:sample` in `android/`.

## From version 1

Films of version 1 play as they are: `intro` once, then `loop` for ever. In code:

| | 1.0 | 2.0 |
|---|---|---|
| Both | `tag.intro`, `tag.loop` | `tag.clips["intro"]`, `tag.clips["loop"]`. The names of the timelines: `tag.names` |
| iOS | `GertieTag(json:)` | Gone. `GertieTag.read(from:)` reads the tag of a file |
| Android | `GertieTag.parse`, the constructor of `GertieTag` | Gone. `GertieTag.read(file)` reads the tag of a file |
| iOS | `switch` over `GertieError` | There is a new case, `noTimeline` |
| Both | The first picture of the loop was shown until the film was ready | The first picture of `main`. When one film replaces another, the picture of the old one |
| iOS | `GertieView.player` | Gone. Use the view: `play`, `onEnd`, `readings` |
| iOS | `GertiePlayer.play()`, `isPlaying`, `currentItem` | `resume()`. `play(_:now:)` asks for a timeline. The other two are gone |
| iOS | `GertiePlayer.layer` was an `AVPlayerLayer` | A `CALayer` |
| iOS | `try await player.load(film)`, `try await GertieTag.read(from:)` | `player.load(film)`, `try GertieTag.read(from:)` |
| iOS | `film.url` | Optional: a film can also come from `Data` |
| Android | `film.file` | May be `null`: a film can also come from a stream or a `ByteArray` |
| Android | `readings.rounds` | `readings.clips` |
| Android | `release()` started from the beginning afterwards | Goes on where it was |
| Tool | `opening` and `loop` had defaults, `size` was `[390, 200]` | Say how long; `size` is `[240, 240]` |

## What was tested, and what was not

Both libraries have tests for the format, for odd and damaged files, and for playing in a real view. They ran in the iOS simulator, on macOS, and on the Android 17 emulator.

**Not tested yet:** real phones of either kind; iOS 15 and 16, whose way of showing pictures is another one; Android versions other than 17; several windows on an iPad. Reports are welcome, above all from old phones. `view.readings` has the numbers.

How to run the tests: [AGENTS.md](AGENTS.md).

## The name

[Gertie the Dinosaur](https://en.wikipedia.org/wiki/Gertie_the_Dinosaur), 1914, by Winsor McCay. He drew key positions first and used the same drawings again for movements that repeat. On the stage he spoke to her, and she did what he asked.

MIT licence.
