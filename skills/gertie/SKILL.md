---
name: gertie
description: Makes, changes and exports Gertie films, which are mp4 animations for iOS and Android apps with transparency, an intro that plays once and a loop that never shows a seam, all described by a tag inside the file. Also puts them into apps with the Gertie library. Use it whenever someone wants an animated header, hero, banner, splash, seasonal theme, sticker or background for a mobile app, wants to replace a heavy or janky Lottie, wants a video with alpha on both platforms, wants to say from which frame a video should loop, asks to turn a clip or screen recording into a looping app animation, or mentions Gertie, .mp4 with transparency, an intro and loop, or a films/ folder with recipes.json, even if they do not name the format.
---

# Gertie films

A Gertie film is one mp4 that an app can download and swap like an image. A tag in its comment says which frames play once, which repeat and where the transparency is. The app has no code for the animation: change the file and every phone shows the new one.

You can make a film in two ways: draw it from a **recipe and a scene** (a small GLSL or canvas program), or **bring in a video** somebody made elsewhere. `scripts/gertie.cjs` does the rest: export, mask, tag, checks, and a page to try them.

Below, `G` stands for `node <folder of this skill>/scripts/gertie.cjs`. Run it anywhere inside the project of the person you work for.

## Start

1. `G doctor`. It needs Node 18, ffmpeg and Google Chrome (Chrome only to draw). If something is missing, say what and ask before you install it.
2. Is there a `films/recipes.json` in the project? Then `G list` and read the recipes: the person may only want a change. If not, `G start` makes the folder.

## Which way

| The person has or wants | Do |
|---|---|
| An idea, a picture, a mood | Write a scene and a recipe, then `look`, then `make` |
| A film from here, "slower", "more blue", "no fade" | Change the recipe, `look`, `make` that one |
| A video file | `G bring clip.mp4 name` with `--loops`, `--close`, `--once`, or `--intro=0-105 --loop=105-600` |
| Other ranges for a finished film | `G tag file.mp4 --loop=150-870`. Nothing is encoded again |
| Doubts about a file | `G info file.mp4` |
| The film in an app | Read `references/ios.md` or `references/android.md` |
| Another tool or player of their own | Read `references/format.md` |

## Draw a film

Read `references/scenes.md` before you write a scene. It has the full list of settings, the helpers and how to avoid a jump in the loop.

A recipe in `films/recipes.json`:

```json
{
  "defaults": { "size": [390, 200], "scale": 3 },
  "films": {
    "balloon": {
      "title": "Balloon", "scene": "balloon", "seeThrough": true,
      "opening": 4, "loop": 16,
      "colors": ["#FFB454", "#7A2E12"], "params": { "wind": 0.4 },
      "variants": { "warm": {}, "cold": { "colors": ["#9CD2FF", "#17324F"] } }
    }
  }
}
```

and its scene in `films/scenes/balloon.glsl` or `balloon.js`. Then:

1. `G look balloon` gives a picture of six moments, over black, white and colour. **Open it and look at it.** Judge it as the person would: is the shape right, is it cut off, does it hold up on white, is there room for the app's text? Change and look again until you would show it. This takes seconds; making the film takes a minute.
2. `G make balloon`. It refuses a film whose loop jumps, that stands still, or that phones cannot decode, and says which. The film before stays in place. Fix the cause; `--anyway` is only for looking at the result.
3. Look at the finished film too. `films/index.html` plays all of them, over four backgrounds.

## Things that decide whether it is good

- **The motion must not stop after the intro.** Glass keeps turning, light keeps passing, dust keeps glinting. One clock runs through intro and loop. A film that freezes after its entrance looks broken. If the person wants it still at the end, set `"loop": false`.
- **Everything ends a loop where it began.** Move things only through `spin`, `sway`, `pulse` and `drift`, or by `phase`. They fit whole rounds into the loop. Anything driven by raw time jumps.
- **The film decides how it ends at the edge, not the app.** `"fade": {"from": 140, "to": 198}` lets it melt into whatever is behind. `"fade": false` keeps it solid. `"seeThrough": true` makes every empty part of the drawing clear. Ask which one is wanted if it is not obvious: two apps may want the same film with different edges, and that is two variants.
- **The app's text goes on top.** Keep the calm part where the text is. `ink` tells the app whether light or dark text can be read. It is measured from the upper half; set it yourself if text sits elsewhere.
- **Do not choose the first look that comes to mind.** Take the subject from the app and the occasion.
- **Rights.** Use only pictures and fonts the person may publish. Do not copy a film they show you; take its idea of movement.

## Size

The limit is 5 MB, and 1 to 3 MB is usual. If a film is too large: raise `quality` by 2 (18 fine, 26 normal, 32 coarse), shorten the loop, or take away fine noise, which costs most. 390 x 200 at scale 3 with the mask is 1170 x 908 pixels.

## When you are done

Give the person the path of the mp4, its size, the lengths of intro and loop, and the page to try it. Say what you checked and what you did not: this tool checks the file, not a phone. If the film goes to a server, also give its `sha256` from `films/films.json`, because `GertieCache` asks for it.
