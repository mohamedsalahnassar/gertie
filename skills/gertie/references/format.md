# The Gertie format, version 2

A Gertie film is an ordinary mp4 with one line of JSON in its comment. The line names parts of the film, says in which order they play, and where in the picture the transparency is stored. Everything else about the file is plain H.264, so any tool can open it.

## The tag

```json
{"gertie":2,"fps":30,"color":[0,0,720,720],"mask":[0,728,720,360],"ink":"dark",
 "clips":{"hello":[0,60],"idle":[60,120],"wave":[120,165],"done":[165,240]},
 "timelines":{
   "main":["hello",{"go":"rest"}],
   "rest":[{"repeat":[{"play":"idle","times":[2,4]},{"pick":["wave",{"hold":[1,2]}]}]}],
   "success":["done"]},
 "cues":{"pop":[190]},
 "stills":{"main":60,"success":239}}
```

| Field | | Meaning |
|---|---|---|
| `gertie` | required | Version of the format: `2` |
| `fps` | required | Frames a second, a whole number from 1 to 120. It must be the constant frame rate of the video |
| `clips` | required | Names and their frames, `[from, to]`, up to 256 |
| `timelines` | required | Names and lists of steps, up to 64. `main` must be there |
| `cues` | optional | Names, each with a frame or a list of frames, up to 256 names. The app hears the name when such a frame is shown |
| `stills` | optional | For a timeline, the frame that stands for it when nothing may move |
| `color` | optional | `[x, y, width, height]` in pixels: where the colours are. Left out: the whole picture |
| `mask` | optional | The same for the transparency. Left out: the film is opaque. It needs `color`, and the two must not overlap, also in version 1 |
| `ink` | optional | `"light"` or `"dark"`: the colour of text that can be read on the film |

- Frames are counted from 0, and the end is not part of the range. `[0,60]` is frames 0 to 59.
- Clips may overlap or lie inside one another.
- Names of clips, timelines and cues begin with a letter, followed by up to 63 letters, digits, `_` or `-`: `[A-Za-z][A-Za-z0-9_-]{0,63}`. `Done` and `done` are two names.
- The line is strict JSON in UTF-8: no comma after the last value, no numbers like `030`, `+30` or `30.`, no line breaks inside a text, no unknown escapes. If a key is there twice, the last one counts. Lists and objects lie at most 24 levels deep.
- The whole line has at most 65536 bytes. The tool stops at 60000.
- Fields that a player does not know are ignored, but not steps that it does not know: see below. So a later version that changes how a film plays has to bring a new kind of step or a higher `gertie`. The tool refuses unknown fields everywhere, because they are nearly always typing mistakes, and names the likely one.

## Steps

| Step | |
|---|---|
| `"idle"` | The clip, once. The same as `{"play":"idle"}` |
| `{"play":"idle","times":3,"speed":1}` | `times`: a number, `[a, b]` for a number by chance, both ends included, or `"forever"`. `speed`: 0.1 to 4 |
| `{"repeat":[...],"times":2}` | A list. Without `times` for ever |
| `{"pick":[...]}` | One step by chance, each as likely as the others, but not the one that the same `pick` took before |
| `{"hold":1.5}` | The picture stays, for seconds. `[a, b]`: by chance between |
| `{"go":"rest"}` | On to another timeline |

A step has exactly one of `play`, `repeat`, `pick`, `hold` and `go`; one with the value `null` counts as wrong. `times` belongs to `play` and `repeat` only, `speed` to `play` only; leave them out rather than writing `null`. A film with any other step is refused.

Limits: 2000 steps in all, 8 levels deep, `times` from 1 to 1000000, `hold` from 0 to 3600. A list must not be empty.

Two special cases:

- **Only waiting, for ever.** A `repeat` without end in which nothing but holds happens is one wait without end. The picture before it stays, and the timeline never ends.
- **Nothing to show.** A thousand steps in a row that show nothing, such as two timelines that only `go` to each other, end the timeline.

## Changing the timeline

The app asks for a timeline by name.

- Without `now`: the clip that is playing goes on to its end, then the new timeline starts. In a `hold` it starts at once. If the app asks again before that, the last one counts.
- With `now`: the new timeline starts with the next picture.
- At the end of a timeline the last picture stays.

## Stills

Which picture stands for a timeline, when the person has asked for less motion or the phone saves power: the one in `stills`; else the first frame of the first thing that repeats for ever; else the last frame of the timeline. For a wait without end it is the picture that stands there: the last one before it, or, if there is none, the earliest frame of all clips.

The cues of the timeline, each once, and its end are reported at once, so that an app which waits for them goes on. An app may answer an end with the next `play`, and that one's end with another. So that this does not turn into a race, the cues and the end of a timeline that was asked for in answer to such a report, from inside it or up to 0.1 seconds after it, are held back, together, for as long as the timeline would have taken, at least 1 second.

## Where it is stored

In the comment field that mp4 files have had since iTunes: `moov / udta / meta / ilst / ©cmt / data`. ffmpeg writes it there:

```sh
ffmpeg -i in.mp4 -c copy -movflags +faststart -metadata comment='{"gertie":2,"fps":30,"clips":{"all":[0,150]},"timelines":{"main":[{"play":"all","times":"forever"}]}}' out.mp4
```

AVFoundation returns the comment as `iTunesMetadataUserComment`. Android's `MediaMetadataRetriever` has no key for it, so the libraries and the tool walk the boxes themselves.

## Rules for the video

| | |
|---|---|
| Codec | H.264, yuv420p, 8 bit. Constant frame rate. One track, no sound |
| Key frames | One at the first frame of every clip, and at the frame after its last one unless the film ends there. So any clip can be cut out and put behind any other. Inside long clips one every 2 seconds, so that a player that comes back from a pause has little to decode |
| Size | Inside 1920 x 1088 or 1088 x 1920, mask included. More is not promised by the decoders of older phones |
| Colours | bt709 primaries and matrix, iec61966-2-1 transfer, limited range. These are the numbers of sRGB, so a film sits next to the colours of the app |
| Order | `moov` before `mdat` (`-movflags +faststart`) |
| Rotation | None. The picture lies upright in the file |
| Edit lists | None. Players ignore them and count the frames that are in the file. A video that was trimmed on a phone often has one, and would show what was cut away: send it through `gertie bring` |
| Joins | Where a timeline brings two clips together, the last picture of the one leads to the first of the other |

## Transparency

H.264 has no alpha channel, so the film carries a second picture: white where the film is solid, black where the app is seen through, grey in between. It lies below the colours at half their height, or beside them at half their width. The tool takes the one that keeps the longer side shorter.

```
+----------------------+  0
|       colours        |  color
+----------------------+  720
| last row, repeated   |  8 rows, so that the encoder does not mix the two
+----------------------+  728
|   mask, half height  |  mask
+----------------------+  1088
```

Players stretch the mask over the colours and compute for each point

```
solid  = clamp((mask - 0.01) / 0.98, 0, 1)
output = (rgb * solid, solid)          premultiplied
```

with `mask` from 0 to 1 after the limited range is expanded. The small correction is there because encoders return 0.996 where white went in, and a film would then never be fully solid or fully clear.

Colours under clear parts still matter, because scaling mixes neighbours. Fill them with the colour of the nearest solid part, not with black, or edges get a dark line.

## What a player has to do

1. Read the comment. None, or one that is no Gertie tag: a plain video. Show all of it, again and again.
2. Refuse the file if the comment begins as a Gertie tag but is damaged, too long or not UTF-8: that is never a plain video. Refuse it also if the tag breaks a rule of this page, if `gertie` is a version it does not know, or if a name, range or rectangle means something that is not there. **Refusing means keeping what is on the screen**, not showing an empty space.
3. Show the first picture of `main` until the video is ready.
4. Play without a gap between clips, also when chance or the app decides which comes next.
5. Stop decoding while the film cannot be seen, and during a `hold`. Go on where it was.
6. Show the still, and report cues and the end, when the person has asked for less motion.

In the repository, `ios/Tests/GertieTests/Films` has small films for these cases, good and bad, and a list of timelines with the order in which they must play. A new player should pass all of them.

## Version 1

Films of version 1 have `intro`, `loop` or both instead of clips and timelines:

```json
{"gertie":1,"fps":30,"intro":[0,150],"loop":[150,870],"color":[0,0,1170,600],"mask":[0,608,1170,300]}
```

A player reads them as two clips with these names, and as `main` = `intro` once, then `loop` for ever. Without `loop` the last picture of the intro stays.
