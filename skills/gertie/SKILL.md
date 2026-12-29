---
name: gertie
description: Makes, changes, checks and builds in Gertie films, which are mp4 animations for iOS and Android apps that carry their own timeline. One file holds named clips, transparency, cues and several timelines, and the app only says play("done"). Use it whenever someone wants something animated in a mobile app, such as a loader, a success or error animation, a mascot or character that reacts, onboarding pages, a splash screen, a sticker, a living background, a header, hero or banner, an empty state, or a seasonal theme. Also use it to turn an mp4, mov, webm, gif or png sequence into a looping or interactive app animation, for video with transparency on both platforms, to replace a heavy or janky Lottie, to say which part of a video plays once and which repeats, to play another part when something happens in the app, or when someone mentions Gertie, GertieView, or a films/ folder with recipes.json, even if they do not name the format.
---

# Gertie films

A Gertie film is one mp4. Its frames are cut into named **clips**, and named **timelines** say in which order the clips play: once, several times, for ever, by chance, slower, with waits. The app shows the film, asks for another timeline when something happens, and hears about **cues** and ends. The app has no animation code: another file is another animation.

```json
"clips":     { "hello": 2, "idle": 2, "wave": 1.5 },
"timelines": { "main": ["hello", { "go": "rest" }],
               "rest": [{ "repeat": [{ "play": "idle", "times": [2, 4] }, "wave"] }],
               "tap":  ["wave", { "go": "rest" }] }
```

There are two ways to a film: **draw** it from a recipe and a scene (a small GLSL or canvas program), or **bring** a video, gif or png sequence that somebody made. `scripts/gertie.cjs` does the rest.

Below, `gertie` stands for `node <folder of this skill>/scripts/gertie.cjs`. In a shell: `gertie() { node /path/to/skills/gertie/scripts/gertie.cjs "$@"; }`

## Start

1. `gertie doctor`. It needs Node 18, ffmpeg, and Google Chrome for drawing. If something is missing, say what, and ask before you install it.
2. If the project has `films/recipes.json`, run `gertie list` and read the recipes. The person may only want a change. If not, `gertie start` in the root of the project makes the folder.

| The person wants | Do |
|---|---|
| Something new from an idea | Steps 1 to 5 below |
| A video, gif or frames in the app | `gertie start` if there is no `films/` yet, then `gertie bring`, see [tool.md](references/tool.md#films-from-elsewhere). Steps 1, 2 and 5 below still hold |
| Other order, speed, waits, cues in a film that is there | Change `timelines` in the recipe and `gertie make name`, or `gertie tag file.mp4 --timelines=...` without a recipe. Nothing is drawn again |
| Other colours, size, pace, look | Change the recipe or its `params`, `gertie look name`, then `gertie make name` |
| To know what a file does | `gertie info file.mp4` |
| The film in an app | [ios.md](references/ios.md), [android.md](references/android.md) |

Is a film the right thing? For a small flat icon that must be sharp at any size, or recoloured by the app, Lottie or the platform's own vectors are better. When something has to follow the finger or show an exact percentage, draw it in the app or use Rive. A film is good for what is rich, soft, lit, textured or full of parts, and for several states of one thing.

## 1. From the wish to a plan

People say "a cute loader" or "make the empty screen nicer". Find out what the app does there, from the code if you have it, and write down:

- **States**: what can go on for any length of time. Waiting, working, listening, asleep, page two. Each is a timeline that repeats.
- **One-offs**: what happens once and leads to a state or ends. Hello, tapped, done, failed, leave.
- **Moments the app must know**: when the tick is there, when the app may show its own content. These are cues.
- **The ground**: does the app shine through (`seeThrough`), does the lower edge melt away (`fade`), or is it solid?
- **Size on the screen** in points.

If one of these cannot be found out or guessed, ask one short question. Otherwise decide, and say what you decided.

Then cut it into clips. **Read [timelines.md](references/timelines.md) for this.** It has plans for loaders, mascots, onboarding, splash screens and more, and the rules behind them. The most important:

- `play("done")` begins when the clip that is playing has ended, so **the length of clips is how fast the film answers**. On average it takes half a clip. States that wait for the app: clips of 1 to 2 seconds, played several times.
- **One home pose.** Every clip of a state begins and ends in it, and one-offs begin and end there too. Then everything joins everything.
- **One beat.** Give the clips lengths of 2, 4, 6 seconds, not 2.3 and 3.1. Every steady movement comes round once in a beat.
- **Alive, not busy.** A calm clip two to four times, then one event by `pick`. A loop with one event in it looks like a machine by the third round.
- `pick` never takes the same twice in a row, so **with two options it simply takes turns**. Three or more make a surprise.

## 2. A still that is good

Read [scenes.md](references/scenes.md) before you write a scene. It has complete scenes to begin with, all settings and helpers.

Decide the subject from the app and what happens there, not the first thing that comes to mind: a loader need not be a ring, and a success need not be a tick with confetti. One idea, one light, few colours, a clear outline. Then write the recipe and the scene, first only the home pose:

`gertie look name --clip=idle --cells=2 --over=light`

It prints the path of a picture. **Open it and look at it.** Would a designer put this into a portfolio? Work on the still until you would say so. Movement does not save a weak picture.

## 3. Movement

Add the clips one after another and look at each closely: `gertie look name --clip=wave --cells=24`. Then all of them with their joins: `gertie look name`. Both take seconds.

After every round write down the three worst faults, and mend them. Four rounds are normal. Look for:

- **Weight.** Before a jump it crouches, after landing it gives way and settles. Nothing starts or stops at full speed (`ease`, `back`, `spring`), and not everything at the same moment.
- **Cut off?** Jumps, shadows and glow must not touch the edge of the picture.
- **On white, on black, on a photo.** The sheet shows all of them. Look for dark or light edges and for shadows that end in a line.
- **Small.** It has to be readable at the size of the app.
- **Joins.** The last rows show the last picture of a clip, the first of the next, and the difference. `JUMPS` names the pair and where.

## 4. Timelines and the film

`gertie make name`. It refuses a film whose clips do not join where its timelines need it, and says which and where. The film before stays. Mend the cause; `--anyway` is only for looking at the result. Other refusals: [scenes.md](references/scenes.md#when-something-is-refused).

Notes such as `think: jumps after sleep` are about orders that only the app can bring about. Go through them. If the app will never ask for it, it is fine; otherwise add a way back, for example a clip `wake`.

Then try it as the app would: `films/index.html` plays the films by the same rules, with a button for each timeline, a switch for "at once", and different backgrounds. If you can open pages, press every button, also in the middle of a clip. In any case look at the finished pictures: `gertie sheet name`.

**Size.** 1 to 3 MB is usual, and the tool says so above 5. What costs most is fine noise: `grain` 0.25 made 11 MB out of 2.9. Also textures that shimmer, and large pictures. What helps: `quality` 2 to 4 higher (22 to 29 is normal, higher is coarser), a smaller `scale`, shorter clips. A longer hold costs nothing.

## 5. Into the app

Read [ios.md](references/ios.md) or [android.md](references/android.md). In short:

```swift
GertieFilmView(film, timeline: sent ? "done" : "work").onEnd { if $0 == "done" { close() } }
```
```kotlin
view.film = film; view.onEnd = { if (it == "done") close() }; view.play("done")
```

- Let the app wait for the **end or a cue**, never for a number of seconds that you copied from the recipe.
- With Reduce Motion, in Low Power Mode or battery saver nothing moves: a still picture stands for each timeline, and the cues and the end are reported at once. So give every state a good picture in `stills`, and the app goes on all the same.
- The film is hidden from VoiceOver and TalkBack. What it says has to be said in the app as well.
- `now: true` cuts in at once. Use it when the answer must come this moment and the cut is hidden by the movement, or when the clip begins where every other one does.

## Rules that decide whether it is good

- **Everything steady comes back after a beat.** Move it with `spin`, `sway`, `pulse`, `drift` or by `phase`, what happens once by `at` and `sec`. Anything driven by raw time or `Math.random()` jumps.
- **The movement does not stop after the entrance**, unless it is meant to end. Frozen looks broken.
- **Text belongs to the app**, not into the film. It has to be translated and read aloud. Keep the calm part of the picture where the text will be; `ink` says whether light or dark text can be read there.
- **Rights.** Use only pictures and fonts that the person may publish. Do not copy a film they show you, take its idea of movement.

## When you are done

Give the person the path of the mp4, its size, a table of timelines and cues with the moment at which the app calls or hears them, the code, and `films/index.html` to try it. Say what you checked and what you did not: the tool checks the file and how clips meet, not a phone. If the film goes to a server, give its `sha256` from `films/films.json`, because `GertieCache` asks for it.

## References

- [timelines.md](references/timelines.md): which clips and timelines for which use, and how chance, waits, joins and stills work
- [scenes.md](references/scenes.md): recipes and drawing, with complete scenes
- [tool.md](references/tool.md): every command, films from videos, gifs and frames, changing finished films
- [ios.md](references/ios.md), [android.md](references/android.md): the libraries
- [format.md](references/format.md): what is in the file, for other tools and players
