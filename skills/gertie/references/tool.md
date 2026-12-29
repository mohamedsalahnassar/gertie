# The tool

`gertie` stands for `node <folder of this skill>/scripts/gertie.cjs`. It needs Node 18 and ffmpeg, and Google Chrome for drawing. Nothing is installed from npm, and nothing leaves the machine. It works anywhere inside a project, which is a folder that has `films/recipes.json`. `info`, `check`, `tag`, `sheet` and `poster` also work on any file outside of one.

1. [The folder](#the-folder)
2. [Commands](#commands)
3. [Films from elsewhere](#films-from-elsewhere)
4. [Changing a finished film](#changing-a-finished-film)
5. [What the checks mean](#what-the-checks-mean)

## The folder

```
films/
  recipes.json     what each film is                         yours
  scenes/          how it is drawn, .glsl or .js              yours
  art/             pictures for scenes                       yours
  files/           the mp4 files, for the app                made
  posters/         a still of each, png                      made
  films.json       a list with sizes, timelines and sha256   made
  index.html       a page to try all films                   made
  look/            contact sheets, refused films             made, not for git
```

## Commands

| | |
|---|---|
| `gertie start` | Begins such a folder here |
| `gertie doctor` | Is everything there that is needed |
| `gertie list` | The films, and whether they are made |
| `gertie look name [variant]` | A contact sheet of all clips and joins, before anything is made. Prints the path of a png |
| `gertie make name [variants]` | The mp4. `all` for all films, `a,b` for two, `1-30` for steps. What has not changed is left alone, `--again` makes it all the same. `--jobs=2` films at a time |
| `gertie bring source name` | A film from a video, gif or frames |
| `gertie tag file` | Other clips, timelines, cues or stills for a finished film |
| `gertie info file` | What is in it, how it plays, in words. `--json` for programs |
| `gertie check [names]` | Tests finished films, all of them without a name |
| `gertie sheet file` | The contact sheet of a finished film |
| `gertie poster file` | One picture as png, with its transparency. `--at=idle:1.5` or `--timeline=rest` |
| `gertie page` | Builds the list and the page again |

`file` is a path, or the name of a film in the project. `look` and `sheet` take `--clip=wave` for one clip, larger; `--cells=24` for more pictures; `--over=dark`, `light`, `photo`, `check` or `#rrggbb` for the ground. `sheet` and `poster` take `--out=file.png`; without it `sheet` writes into `films/look`, or outside of a project into the folder where you are, and `poster` always into that folder. All three print the path.

A new order in a recipe that needs no new pictures is made in a second or two: `make` sees that only `timelines`, `cues`, `stills`, `title`, `note` or `ink` changed, and writes the tag.

The exit code is 0 when all is well and 1 when something is wrong. A `note:` never fails.

## Films from elsewhere

`gertie bring source name` takes everything that ffmpeg reads, gifs, and folders of png or jpg files in the order of their numbers. Transparency is kept: from png, gif, ProRes 4444, WebM, and HEVC with alpha (that one needs ffmpeg 8). Sound is left out.

It writes into `films/files`, so a project without `films/recipes.json` needs `gertie start` first. No recipe is made: to change the film later, `bring` it again or use `gertie tag`.

**Videos from phones** often lie turned in the file, or still hold what was cut away. `info` says so, and `tag`, `sheet` and `poster` stop there; `bring` makes an upright film of what is meant to be seen. `info` counts the hidden pictures too. So take the frame numbers from a first `bring` with `--once`, and then `bring` the original again with your clips.

**First look.** `gertie info clip.mp4` gives frames and rate. `gertie sheet clip.mp4 --cells=48` shows the pictures with their times; the frame is the time multiplied by the rate. For the exact frame of a pose, `gertie poster clip.mp4 --at=150` shows a single one.

**Then say how it plays**, with one of these:

| | |
|---|---|
| `--loops` | It comes round already |
| `--close`, `--close=0.5` | It does not. The first second (or half) is laid softly over the last, and the film gets shorter by that. Good for water, smoke, crowds, light. Bad for a figure, which would be seen twice |
| `--once` | Plays once, and the last picture stays |
| `--clips=... --timelines=...` | Everything else |

```sh
gertie bring robot.mov robot \
  --clips='{"enter":[0,60],"idle":[60,150],"nod":[150,195]}' \
  --timelines='{"main":["enter",{"go":"rest"}],"rest":[{"play":"idle","times":"forever"}],"yes":["nod",{"go":"rest"}]}' \
  --cues='{"nodded":["nod",0.6]}' --size=720x720
```

- A clip is `[from, to]` in frames of the source **at the rate of the film**; `to` is the first frame that is not in it. Numbers instead, `{"enter":2,"idle":3}`, are seconds one after another. Long JSON may lie in a file: `--clips=clips.json`.
- Frames that are in no clip are left out of the film, and the tool counts anew. You need not cut anything first.
- `--intro=0-105 --loop=105-600` is short for two clips with these names.

| Setting | |
|---|---|
| `--size=720x720` | Pixels. What sticks out is cut off, in the middle |
| `--fps=30` | Default: the rate of the source |
| `--fade=480-660` | Melts away between these rows of pixels, from the top |
| `--mask=below`, `beside` | Where the transparency lies. Default: what fits better |
| `--quality=22` | Higher is smaller and coarser |
| `--ink=light`, `--title=`, `--note=` | |

**The joins of a filmed or bought video.** The tool refuses clips that do not meet, and says where in the picture they differ. What can be done, best first:

1. Other frames. Movements often come back to the same pose: compare the pictures in the sheet, and move the ends.
2. `--close` for a film that is one loop.
3. Go on in one direction only: `enter`, then a `hold` on its last picture, instead of a loop that is not there.
4. Ask whoever made it for clips that begin and end in one pose.
5. `--anyway` keeps the jump. Only if the person has seen it.

## Changing a finished film

```sh
gertie tag films/files/robot.mp4 --timelines='{"main":["enter",{"go":"rest"}],"rest":[{"repeat":[{"play":"idle","times":[3,6]},"nod"]}]}'
gertie tag robot.mp4 --cues='{"in":["enter",1.8]}' --out=robot-2.mp4
```

`--clips`, `--timelines`, `--cues` and `--stills` each replace **all** that was there, and those that you do not give stay. So `--timelines` with one timeline takes the others away. To change one of several, take the present ones from `gertie info file --json` (under `tag`) and give them all again. If a timeline goes that has a still, give `--stills` too; `--stills='{}'` takes all of them away. `--ink`, `--color=x,y,w,h` and `--mask=x,y,w,h` (or `none`) say what is in the picture. `--tag=` takes the whole line.

The pictures are copied, bit by bit. Only when a clip begins where there is no key frame is the film encoded again, and the tool says so. `--again` does that on purpose: it puts a key frame every 2 seconds, so that a player that was away for a moment is back sooner. Films that were made before version 2 gain by it. A film whose tag would be refused stays as it was. The tool is stricter than the players: it also refuses fields that it does not know, and names the likely one, such as `Did you mean "times"?`.

If the tag in the file is damaged, `tag` stops, because it would lose what the tag says about colours and mask. `--tag='{...}'` writes a whole new one.

If the film has a recipe, change the recipe: the next `make` writes its timelines again.

## What the checks mean

`gertie check` fails when a phone would not play the film as its tag says: codec, colours, rate, index, tag, key frames, size, a turned picture, an edit list, and joins.

**Size and speed.** `speed` counts: 60 pictures a second at speed 2.5 are 150 for the video chip. Above 1920 x 1088 at 60 there is a note, more work than 4096 x 2304 at 60 is a fault.

**Joins.** For each pair of clips that a timeline can bring together, the last picture of the one and the first of the other are compared, and held against the change between the pictures around them. So fast movement may change much, and a still scene hardly anything. A jump is a fault.

**Orders of the app.** `play()` can bring any clip before a timeline. Those pairs are only noted, because the tool does not know what the app will ask for:

```
note: when the app calls play(), some orders jump. Fine for those it never asks for. 4 timelines smooth after every clip
         wake: smooth after sleep; jumps after idle, wave
```

**What it cannot see**: whether the film is good, and how a real phone plays it. For the first, look at the sheets. For the second, there are `readings` in both libraries.
