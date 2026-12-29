# The Gertie format, version 1

A Gertie film is an ordinary mp4 with one line of JSON in its comment. The line says which frames play once, which frames repeat, and where in the picture the transparency is stored. Everything else about the file is plain H.264, so any tool can open it.

## The tag

```json
{"gertie":1,"fps":30,"intro":[0,150],"loop":[150,870],"color":[0,0,1170,600],"mask":[0,608,1170,300],"ink":"light"}
```

| Field | | Meaning |
|---|---|---|
| `gertie` | required | Version of the format: `1` |
| `fps` | required | Frames a second, a whole number from 1 to 120. It must be the constant frame rate of the video |
| `intro` | see below | `[from, to]`: these frames play once |
| `loop` | see below | `[from, to]`: these frames repeat until the film is taken away |
| `color` | optional | `[x, y, width, height]` in pixels: where the colours are. Left out: the whole picture |
| `mask` | optional | `[x, y, width, height]` in pixels: where the transparency is. Left out: the film is opaque |
| `ink` | optional | `"light"` or `"dark"`: the colour of text that can be read on the film |

- Frames are counted from 0 and the end is not part of the range. `[0,150]` is frames 0 to 149.
- At least one of `intro` and `loop` must be there. Without `intro` the loop starts at once. Without `loop` the last frame of the intro stays.
- `loop` may begin anywhere, also before the intro ends. Most films have the loop right after the intro.
- Fields a player does not know are ignored.

## Where it is stored

In the comment field that mp4 files have had since iTunes: `moov / udta / meta / ilst / ©cmt / data`. ffmpeg writes it there:

```sh
ffmpeg -i in.mp4 -c copy -movflags +faststart \
  -metadata comment='{"gertie":1,"fps":30,"intro":[0,150],"loop":[150,870]}' out.mp4
```

That is enough to turn any video with suitable key frames into a film. Nothing is encoded again.

A field with a name of its own would have been tidier, but AVFoundation did not return the names of such fields when this was tested. The comment is returned by AVFoundation as `iTunesMetadataUserComment`. Android's `MediaMetadataRetriever` has no key for it, so the Android library walks the boxes itself, in about 20 lines.

## Rules for the video

| | |
|---|---|
| Codec | H.264, yuv420p, 8 bit. Constant frame rate. No sound |
| Key frames | One at `intro[0]` and one at `loop[0]`. A player can only jump to a key frame without decoding what lies before it |
| Size | Inside 1920 x 1088 or 1088 x 1920, mask included. More is not promised by the decoders of older phones |
| Colours | Tagged bt709 primaries, iec61966-2-1 transfer, bt709 matrix, limited range. These are the numbers of sRGB, so a film sits next to the app's own colours |
| Order | `moov` before `mdat` (`-movflags +faststart`) |
| The join | The frame after the last one of the loop would look like the first one. That is the work of whoever makes the film. `gertie.cjs` measures it |

## Transparency

H.264 has no alpha channel, so the film carries a second picture below the first: white where the film is solid, black where the app is seen through, grey in between.

```
+----------------------+  0
|                      |
|       colours        |  color
|                      |
+----------------------+  600
| last row, repeated   |  8 rows, so that the encoder does not mix the two
+----------------------+  608
|   mask, half height  |  mask
+----------------------+  908
```

The mask may be smaller than the colours; players stretch it. Half height saves decoding and is not visible in soft fades.

For each point a player computes

```
solid  = clamp((mask - 0.01) / 0.98, 0, 1)
output = (rgb * solid, solid)          premultiplied
```

with `mask` from 0 to 1 after the limited range is expanded. The small correction is there because encoders return 0.996 where white went in, and a film would then never be fully solid or fully clear.

Colours under clear parts still matter, because scaling mixes neighbours. Fill them with the colour of the nearest solid part, not with black, or edges get a dark line.

## What a player has to do

1. Read the comment. None, or no `"gertie"` in it: a plain video. Show all of it, repeat from end to end.
2. Refuse the file if the tag cannot be parsed, if `gertie` is not a version the player knows, or if a range or rectangle names frames or pixels that are not there. **Refusing means keeping what is on the screen**, not showing an empty space.
3. Show the first frame of the loop as a still until the video is ready. Without a loop, the last frame of the intro.
4. Play the intro once, then the loop without a gap.
5. Stop decoding while the film cannot be seen. Show the still when the person has asked for less motion.

`ios/Tests/GertieTests/Films` has a small file for each of these cases, good and bad. A new player should pass all of them.
