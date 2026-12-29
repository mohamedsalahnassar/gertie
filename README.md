# Gertie

**One mp4 that knows when to loop.** Gertie films are animations for iOS and Android apps: transparent, with an intro that plays once and a loop that repeats, all in one ordinary mp4 you can download and swap like an image.

![Four example films, playing over different backgrounds](films/preview.webp)

The file says for itself how it wants to be played, in its own metadata:

```json
{"gertie":1,"fps":30,"intro":[0,150],"loop":[150,870],"color":[0,0,1170,600],"mask":[0,608,1170,300],"ink":"light"}
```

Frames 0 to 149 once, 150 to 869 again and again, and the transparency is in the lower part of the picture. Your app contains a player and no animation code. A new file is a new animation, without a release.

In the repository:

- **a library for iOS** (Swift Package) and **one for Android** that read the tag and play the film,
- **a skill for AI agents** that draws films, turns existing videos into films, exports and checks them,
- **examples**, two sample apps, and [the format](skills/gertie/references/format.md) on one page.

## Play a film

iOS 15 and later. Add the package `https://github.com/mohamedsalahnassar/gertie`, then:

```swift
import Gertie

GertieFilmView(film)                                    // SwiftUI. GertieView is the UIKit one
film = try await GertieFilm.open(url)                   // throws on a bad file, so the old film stays
film = try await GertieCache().film(from: url, sha256: "...")
```

Android 7 and later. Add `com.github.mohamedsalahnassar:gertie:1.0.0` from jitpack.io, or the aar from the [releases](https://github.com/mohamedsalahnassar/gertie/releases):

```kotlin
val view = GertieView(context)                          // or in a layout, or in an AndroidView
view.film = GertieFilm.open(file)                       // open it away from the main thread
view.film = GertieCache(context).film(URL(url), sha256)
```

More: [iOS](skills/gertie/references/ios.md), [Android](skills/gertie/references/android.md). Both views rest when they are not on the screen, show a still picture when the person asked for less motion, and refuse damaged files.

## Make a film with an agent

Give your agent the skill:

```sh
npx skills add mohamedsalahnassar/gertie        # Claude Code, Codex, Cursor and others
```

In Claude Code also: `/plugin marketplace add mohamedsalahnassar/gertie`, then `/plugin install gertie@gertie`. Or copy the folder `skills/gertie` to where your agent looks for skills. In a clone of this repository it is already there.

Then ask for what you want:

> Make a header with paper boats drifting past, clear around the boats, 4 seconds of intro.

> Here is clip.mp4 from our designer. Frames 0 to 105 are the entrance, the rest loops. Fade out the lower edge.

> The rain film again, slower and without the fade.

## Make a film by hand

You need Node 18, ffmpeg and, for drawing, Google Chrome. Nothing is installed from npm.

```sh
G="node skills/gertie/scripts/gertie.cjs"
$G look koi                                         # six moments as a picture, in seconds
$G make koi                                         # the mp4, checked
$G bring clip.mp4 hello --intro=0-105 --loop=105-600 --fade=140-198
$G tag hello.mp4 --loop=150-870                     # other ranges, nothing is encoded again
$G info hello.mp4
```

Open `films/index.html` to see all films play. The scenes are in [films/scenes](films/scenes), their settings in [films/recipes.json](films/recipes.json).

## Why not ...

- **Lottie?** Good for icons and simple shapes, and it stays sharp at any size. With hundreds of moving parts, blur or glass, the phone has to draw all of it for every frame. A film costs the same whatever is in it, because the video chip does the work. For small vector icons keep Lottie.
- **HEVC with alpha, or WebM?** HEVC with alpha is for Apple devices, WebM with alpha is not played by AVFoundation. H.264 with a mask is one file for both.
- **[VAP](https://github.com/Tencent/vap), [YYEVA](https://github.com/yylive/YYEVA), [AlphaPlayer](https://github.com/bytedance/AlphaPlayer)?** They play mp4 with a mask too and are made for effects that play once or repeat as a whole. We found none that reads an intro and a loop from the file.

## Limits

- A film has a fixed size in pixels, text inside it cannot be translated, and nobody can interact with it.
- 30 seconds of loop, 5 MB and 1920 x 1088 pixels are what the export tool allows. The format allows more length.
- Version 1.0 was tested in the iOS simulator, on macOS and in the Android emulator. **It has not been run on real phones yet.** The Android emulator we used cannot decode any video on its video chip, so on Android only the software decoder has been seen at work. Reports are welcome, especially from old ones. On Android `view.readings` has the numbers.

## Tests

```sh
swift test
cd android && ./gradlew :gertie:testDebugUnitTest
node skills/gertie/scripts/gertie.cjs check
```

## The name

[Gertie the Dinosaur](https://en.wikipedia.org/wiki/Gertie_the_Dinosaur), 1914, by Winsor McCay. He drew key positions first and used the same drawings again for movements that repeat, which is what this format does.

MIT licence.
