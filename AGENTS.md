# For agents

**To make, change or build in a film, follow `skills/gertie/SKILL.md`.** Do not write an export or a player of your own. The rest of this page is for work on Gertie itself.

## What is where

| | |
|---|---|
| `skills/gertie/` | The skill. It is copied to other places without the rest, so nothing in it may refer to files outside of it |
| `skills/gertie/references/format.md` | The one description of the format |
| `skills/gertie/assets/timeline.js` | The reference for timelines: reading a tag, what plays next, stills, joins |
| `skills/gertie/scripts/gertie.cjs`, `media.cjs`, `chrome.cjs` | The tool: commands, everything with ffmpeg and pixels, Chrome |
| `skills/gertie/assets/draw/` | What scenes are drawn with |
| `ios/Sources/Gertie`, `Package.swift` | The library for iOS. `ios/Sample` is the app |
| `android/gertie`, `android/sample` | The library for Android, and the app |
| `films/recipes.json`, `films/scenes`, `films/art` | The examples. `files`, `posters`, `films.json` and `index.html` are made from them by the tool: never edit those |
| `tests/` | Tests of the tool, and what makes the shared test files |

## Tests

```sh
node tests/tool.cjs                                      # the tool. With a word, only tests with that word in their name
swift test                                               # iOS library on macOS
cd ios/Sample && xcodegen generate && xcodebuild test -scheme GertieSample -destination 'platform=iOS Simulator,name=<one you have>'   # the view
cd android && ./gradlew :gertie:testDebugUnitTest        # Android library
cd android && ./gradlew :gertie:connectedDebugAndroidTest   # the view, on an emulator or phone
node skills/gertie/scripts/gertie.cjs check              # the example films
```

The tool needs Node 18, ffmpeg and Google Chrome. Android needs a JDK from 17 on.

## Rules

- **Three players, one behaviour.** `timeline.js`, Swift and Kotlin have to do exactly the same. The cases they share are in `ios/Tests/GertieTests/Films/timelines.json`, made by `node tests/make-timelines.cjs` from the reference. To change how timelines work: the reference first, a case in that script, run it, read the difference in the json, then Swift and Kotlin.
- The small films for tests, good and bad, are made by `tests/make-films.sh`. Both libraries read them from the same folder.
- A change to the format changes `format.md`, all three players and their tests. Films of version 1 have to play.
- No new dependencies. The tool uses nothing from npm, the iOS library only what Apple ships, the Android library only `media3-exoplayer`.
- Every command and every snippet in the documentation has to work as it stands.
- Say what was tested and what was not. The simulator and the emulator show whether something works, not how fast it is on a phone.
- Films go into the repository only after `check` finds no faults and somebody has looked at their sheets. Keep them small: every version of a film stays in the history.
- The version number is in `.claude-plugin/plugin.json`, `android/gertie/build.gradle.kts`, `android/sample/build.gradle.kts`, `ios/Sample/project.yml`, and in the install lines of `README.md`, `ios.md` and `android.md`.
