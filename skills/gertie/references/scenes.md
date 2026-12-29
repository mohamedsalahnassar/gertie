# Drawing a film

A film is drawn from a recipe in `films/recipes.json` and a scene in `films/scenes`. The scene is a function that draws one moment. The tool asks it for every picture.

1. [Three scenes to begin with](#three-scenes-to-begin-with)
2. [Settings of a recipe](#settings-of-a-recipe)
3. [Time](#time)
4. [GLSL: flat pictures](#glsl-flat-pictures)
5. [GLSL: solid things with soft light](#glsl-solid-things-with-soft-light)
6. [Canvas](#canvas)
7. [Light, edges and size](#light-edges-and-size)
8. [Variants, steps, pictures](#variants-steps-pictures)
9. [When something is refused](#when-something-is-refused)

Which kind? **Solid GLSL** for objects and figures with volume, soft shadows and light: it looks expensive and is short to write. **Flat GLSL** for skies, water, patterns, light, everything that fills the picture. **Canvas** for outlines, pictures, and figures in a flat style.

## Three scenes to begin with

They work as they are. Put the recipes into `films/recipes.json` and the scenes into `films/scenes`, look at them, and change them into what you need.

```json
{
  "defaults": { "scale": 3, "fps": 30 },
  "films": {
    "pebble": {
      "title": "Pebble", "note": "For an empty list. Hops when it is tapped",
      "scene": "pebble", "size": [200, 200], "samples": 2, "seeThrough": true,
      "beat": 2,
      "clips": { "hello": 2, "idle": 2, "blink": 2, "hop": 2 },
      "timelines": {
        "main": ["hello", { "go": "rest" }],
        "rest": [{ "repeat": [{ "play": "idle", "times": [1, 3] }, "blink"] }],
        "tap": ["hop", { "go": "rest" }]
      },
      "cues": { "land": [["hello", 0.45], ["hop", 0.9]] },
      "stills": { "tap": ["hop", 0.5] },
      "colors": ["#F2A33A", "#2B2433"],
      "params": { "height": 0.7 }
    },
    "sprout": {
      "title": "Sprout", "scene": "sprout", "size": [200, 200], "seeThrough": true, "beat": 3,
      "clips": { "grow": 2, "still": 3, "gust": 3 },
      "timelines": { "main": ["grow", { "repeat": [{ "play": "still", "times": [1, 2] }, "gust"] }] },
      "colors": ["#3F8F5B", "#7CC36A", "#C8643B"]
    },
    "hills": {
      "title": "Morning hills", "scene": "hills", "size": [390, 220], "fade": { "from": 150, "to": 216 },
      "opening": 1, "loop": 8,
      "colors": ["#F7D9B0", "#F2A07B", "#3F6F73", "#1F4450", "#FFF4DC"],
      "variants": { "day": { "colors": ["#CDE8F2", "#8CC6E0", "#5E9C6B", "#2F6B52", "#FFFFFF"] }, "morning": {} }
    }
  }
}
```

`films/scenes/pebble.glsl`, a figure made of soft solid shapes:

```glsl
// A pebble with eyes. colors: stone, eyes. params: height of the hop
float up=0.,big=1.,high=1.,lid=0.,tilt=0.;              // the pose: off the floor, size, 1 is upright and less is squashed, eyes shut
vec3 into(vec3 p){p.y-=up;p/=big;p.xy=rot(tilt)*p.xy;p.y/=high;p.xz*=sqrt(high);return p;}   // flatter is also wider
vec2 map(vec3 p){
  vec3 q=into(p);float d=melt(sdEgg(q-vec3(0,.55,0),vec3(.80,.56,.62)),sdEgg(q-vec3(.16,.98,-.02),vec3(.46,.42,.42)),.3);
  vec3 e=q-vec3(.16,.98,.40);e.x=abs(e.x)-.17;          // abs: two eyes for one
  vec2 r=near(vec2(d,1.),vec2(sdEgg(e,vec3(.062,.10*(1.-.9*lid)+.004,.05)),2.));
  r.x*=.8*big;return r;}                                // the size again, and a little less: a stretched shape has no exact distances
Stuff stuff(float id,vec3 p){if(id<1.5)return clay(col[0]);return gloss(col[1]);}
vec4 scene(vec2 p){
  hull=vec4(0,1.,0,1.9);sunSize=.24;
  high=1.+.018*sway(TAU/2.,0.);tilt=.03*sway(TAU/2.,1.);              // it breathes, in every clip
  if(clip==CLIP_hello){big=max(.001,back(part(.1,.5)));high*=1.+.16*bump(.1,.6)-.14*bump(.45,.85)+.05*bump(.75,1.15);lid=1.-ease(part(.9,1.05))+bump(1.3,1.5);}
  if(clip==CLIP_blink)lid=bump(.5,.72)+bump(.85,1.07);
  if(clip==CLIP_hop){float t=part(.30,.90);up=height*4.*t*(1.-t);tilt+=.10*bump(.3,.9);                                  // crouch, fly, land, settle
    high*=1.-.24*bump(.0,.42)+.12*bump(.30,.70)-.26*bump(.84,1.20)+.07*bump(1.1,1.5);lid=bump(.86,1.3);}
  if(big<.01)return vec4(0);
  return stage(p,camera(vec3(0,2.2,8.),vec3(0,.86,0),4.6),0.,.5);}    // what map() says, and its shadow on a floor that nobody sees
```

`films/scenes/sprout.js`, drawn on a canvas:

```js
// A plant in a pot. colors: stem, leaves, pot
Scenes.sprout = {
  draw(x, s) {
    const g = s.clip === 'grow' ? s.back(s.part(.2, 1.7)) : 1, gust = s.clip === 'gust' ? s.bump(.2, 2.6) : 0;
    const bend = 5 * s.sway(2.1) + 26 * gust + 6 * gust * Math.sin(s.sec * 14);        // the wind, with a tremble in it
    s.shadow(x, 104, 172, 52, 9, .4);
    const at = t => [100 + bend * t * t, 132 - 82 * g * t];                            // a point on the stem, 0 to 1
    x.fillStyle = s.colors[0]; x.fill(s.tube([0, .35, .7, 1].map(t => [...at(t), 3.2 - 1.4 * t])));
    for (const [t, side, size] of [[.45, -1, 30], [.62, 1, 36], [.98, -1, 24], [1, 1, 28]]) {
      const [X, Y] = at(t), k = size * s.ease(s.part(.5 + t * .6, 1.2 + t * .6) + (s.clip !== 'grow')); if (k < .5) continue;
      x.save(); x.translate(X, Y); x.rotate(side * (-.45 + .012 * bend * t + .05 * s.sway(2.1, 1 + t))); x.scale(side, 1);
      s.clay(x, s.blob([[0, 0], [k * .5, -k * .36], [k * 1.1, -k * .12], [k * .55, k * .16]]), s.colors[1], [0, -k * .4, k * 1.1, k * .6], { gloss: .15 }); x.restore();
    }
    s.clay(x, s.blob([[74, 128], [100, 126], [126, 128], [120, 166], [100, 172], [80, 166]]), s.colors[2], [72, 124, 56, 50], { gloss: .3 });
  },
};
```

`films/scenes/hills.glsl`, a landscape that fades out below:

```glsl
// colors: sky low, sky high, near hills, far hills, sun
float ridge(float x,float n){return 26.*noise(vec2(x*.012+n*7.,n))+7.*noise(vec2(x*.05,n*3.));}
vec4 scene(vec2 p){
  vec3 c=blend(col[1],col[0],p.y/150.);
  float d=length(p-vec2(286.,84.-30.*ease(open)))-19.;c=mix(c,col[4],edge(d));c+=.22*halo(d,46.)*col[4]*(.9+.1*sway(1.6,0.));
  float w=drift(p*vec2(.011,.034),vec2(.10,0.));c=mix(c,col[4],.55*smoothstep(.56,.80,w)*smoothstep(120.,40.,p.y));   // clouds
  for(float n=0.;n<4.;n++){float y=96.+n*22.-ridge(p.x,n);vec3 h=blend(blend(col[0],col[2],.35+.2*n),col[3],n*.16);c=mix(c,blend(h,col[0],.30*smoothstep(y,y+46.,p.y)),edge(y-p.y));}
  return vec4(c,1.);}
```

## Settings of a recipe

`defaults` applies to all films, then come the settings of the film, then those of the variant. An unknown setting is an error, so a typing mistake does not go unnoticed.

| Setting | Default | |
|---|---|---|
| `title`, `note` | | For people |
| `scene` | | The name of the file in `films/scenes`, or `"picture"` |
| `size` | `[240, 240]` | In points, as the app will show it |
| `scale` | `3` | Pixels to a point. 2 is enough for full screens |
| `fps` | `30` | 60 only for fast movement: it costs twice the work on the phone |
| `clips` | | `{ "hello": 2, "idle": 4 }`: seconds, in the order in which they lie in the file |
| `opening`, `loop` | | A short form instead of `clips`: seconds of a clip `intro` and a clip `loop`, which repeats. `false` leaves one out |
| `timelines` | all clips once, the last one for ever | See [timelines.md](timelines.md) |
| `cues`, `stills` | | `{ "pop": ["hello", 0.4] }`: 0.4 s into that clip. A cue may be a list of such moments |
| `beat` | see [Time](#time) | Seconds after which every steady movement is back at its start |
| `seeThrough` | `false` | Empty parts of the drawing are clear in the app |
| `fade` | none | `{ "from": 150, "to": 216 }`: solid above `from`, gone below `to`, in points from the top |
| `mask` | | A picture in `films/`, white for solid, for a shape of your own. Works on top of the other two |
| `maskAt` | what fits | `"below"` or `"beside"`: where the transparency lies in the file |
| `edge` | a mean colour | The colour in the file under parts that are clear. Nobody sees it |
| `colors` | | Up to six `"#rrggbb"`. `col[0]` in GLSL, `s.colors[0]` on a canvas |
| `params` | | Your own numbers, for what somebody may want to change. In GLSL they are uniforms of the same name, and `[1, 2, 3]` is a `vec3` |
| `samples` | `1` | 2 draws four points for each pixel, for smooth edges. Use it for solid things |
| `quality` | `24` | 18 is very fine, 30 is coarse. Higher makes a smaller file |
| `grain` | `0` | Film grain. 0.05 hides steps in soft dark gradients. From 0.1 up it costs many bytes: 0.25 made 11 MB out of 2.9 |
| `camera` | | `{ "zoom": 1.2, "x": 0, "y": -10 }` on the finished picture |
| `grade` | | `{ "hue": 0, "saturation": 1, "brightness": 1, "contrast": 1 }` |
| `pace` | `1` | How fast the scene's clock runs: 0.5 is half as fast. It changes `T` and what comes from it, not `at` and `sec` |
| `clock` | `12` | Where the clock stands when a beat begins. Another number, another arrangement |
| `ink` | measured | `"light"` or `"dark"`: text that can be read on the upper half |
| `picture` | | With `"scene": "picture"`: a file in `films/` |
| `variants`, `steps` | | See [below](#variants-steps-pictures) |

## Time

There are two kinds of movement, and they are written in two ways.

**What happens once in a clip** (a jump, a blink, an entrance) comes from the time in that clip, and must be back at the home pose at its end.

| GLSL | Canvas | |
|---|---|---|
| `clip == CLIP_hop` | `s.clip === 'hop'` | Which clip is drawn. In GLSL a clip that the recipe does not have is allowed, so one scene can serve several films |
| `sec`, `len`, `at` | `s.sec`, `s.len`, `s.at` | Seconds since the clip began, its length, 0 to 1 over the clip |
| `part(.3, .9)` | `s.part(.3, .9)` | 0 to 1 while the clip goes from second 0.3 to 0.9 |
| `bump(.3, .9)` | `s.bump(.3, .9)` | 0, up to 1, 0 again in that time. For everything that comes and goes |
| | `s.keys([[0, 0], [.5, 20], [1, 0]])` | Through pairs of second and value |
| `open` | `s.open` | 0 to 1 over the first clip, 1 in all others. For entrances. A first clip that repeats is no entrance: there it is 1 |
| `ease easeIn easeOut` | the same | Soft at both ends, only at the beginning, only at the end |
| `back spring bounce` | the same | A little too far and home; swinging: `spring(t, 2.)`; bouncing |

A movement with weight has parts: `high = 1 - .24*bump(0,.42) + .12*bump(.3,.7) - .26*bump(.84,1.2)` crouches, stretches in the air, and gives way on landing. `bump`s that overlap add up without a jump.

**What goes on all the time** (breathing, floating, turning, waves) must be at the same point at the end of every clip. The clock `T` runs in beats. The helpers take the speed that you wish for and use the nearest one that makes whole rounds in one beat.

| Helper | For | Example |
|---|---|---|
| `spin(w)` | Turning, `w` in radians a second | `p = rot(spin(.8)) * p` |
| `sway(w, ph)` | Back and forth, -1 to 1 | `x += 6. * sway(3., 1.)` |
| `pulse(seconds, ph, sharp)` | Mostly dark, then it swells and fades, 0 to 1 | `glow *= pulse(2., .3, 4.)` |
| `drift(p, v)` | Noise that streams (GLSL) | `drift(p * .02, vec2(.1, 0.))` |
| `flow(p, much)`, `clouds(p, much)` | Noise and clouds that change where they are (GLSL) | `clouds(p * .01, .6)` |
| `phase` | 0 to 1 once in a beat | `sin(phase * TAU)` |

With a beat of 2 seconds the slowest movement takes 2 seconds, however small `w` is. For slow things give the film a longer beat, and its clips lengths that fit.

What goes wrong most often:

- `sin(T * 1.3)`, `s.t`, `Math.random()`, `noise(p + T)`. Use the helpers, and `h1`, `h2` or `s.hash` for chance.
- An angle multiplied after `spin`: `2.5 * spin(.2)` is no whole round. Write `spin(.5)`.
- A one-off that has not come back: `ease(at)` in a clip that others follow. Use `bump`, or `ease(part(..)) - ease(part(..))`.
- A position from `phase` that ends elsewhere, such as `x = phase * width`. Let it leave the picture, or wrap it with `fract(phase + offset)`.

## GLSL: flat pictures

One function, `vec4 scene(vec2 p)`. `p` is in points, `0,0` at the top left, y goes down. It returns `vec4(colour, solid)`: the colour in the numbers of sRGB, and beside it how solid the point is, both 0 to 1. **Do not multiply the colour** by how solid it is: a soft yellow light is `vec4(1., .8, .4, .5 * k)`, not `vec4(1., .8, .4, 1.) * .5 * k`, which is grey on white.

Besides time there is: `size`, `px` (drawn pixels to a point), `col[6]`, your `params`, `step_`, `frame_`, `TAU`, `sat`, `rot(angle)`.

| | |
|---|---|
| Edges | `edge(d)`: 1 inside, 0 outside, one pixel soft. `d` is the distance to the outline in points |
| Shapes | `length(p - c) - r`, `sdBox(p, halfSize, corner)`, `sdLine(p, a, b, r)`, `sdRing(p, R, r)`. `melt(a, b, k)` lets two flow together, `carve(a, b, k)` takes b away |
| Light | `halo(d, r)`: light around a shape, 1 at the shape, half at `r`, gone at about `5 * r`. Keep `r` small, or fade it before the edge of the picture. `glitter(p)`: slow white specks, add it |
| Noise | `h1`, `h2`, `noise(p)` with 2, 3 or 4 numbers, `fbm(p)` |
| Colour | `blend(a, b, t)` mixes as light does, without grey between. `lin` and `srgb` go to linear light and back, `film(c)` brings any strength of it into range |
| Layers | `over(a, b)`: a in front of b |

## GLSL: solid things with soft light

A scene that has these two functions gets a camera, light, soft shadows and materials:

- `vec2 map(vec3 p)`: the distance from `p` to the nearest surface, and a number for what it is made of. y is up.
- `Stuff stuff(float id, vec3 p)`: the material for that number.

`scene()` first sets the pose, in variables of the scene that `map()` reads, and then returns `stage(p, camera, floor, strength)`: the things, and the shadow they throw on a floor that is not seen. `solid(p, camera)` is without the shadow, `contact(p, camera, floor, strength)` only the shadow.

| | |
|---|---|
| Shapes | `sdBall(p, r)`, `sdEgg(p, radii)`, `sdBox(p, halfSize, corner)`, `sdLine(p, a, b, r)`, `sdLimb(p, a, b, r1, r2)`, `sdRing(p, R, r)` flat, `sdDrum(p, halfHeight, R, corner)` upright, `sdArc(p, sinCos, R, r)` |
| Together | `near(a, b)` for two things, `melt(a, b, k)` for one that flows out of the other, `carve(a, b, k)` |
| Materials | `clay` soft, `satin` painted, `gloss` lacquer, `metal`, `glass` (the app shows through), `lamp(c, k)` gives light. `mixed(a, b, t)` between two, for stripes and patterns |
| Camera | `camera(eye, look, zoom)`: zoom 1 is wide, 3 like a portrait, 4.6 far away and calm |
| Light | `sun` direction, `sunSize` 0.02 hard to 0.3 soft, `sunLight`, `skyLight`, `floorLight`. Set them at the top of `scene()`. For a lamp that stands in the scene, `shadowAt(p, direction, far)` gives its shadow; `far` is the distance to the lamp, so that things behind it throw none |
| `shadowEdge` | The floor shadow fades over the last 0.07 of the picture, so that it never ends in a line. `shadowEdge = 0.;` for a floor that fills the picture |
| `hull` | A ball around everything that is drawn: `vec4(middle, radius)`. Twice as fast. What lies outside of it is cut off, so mind the jumps |

- `?:` cannot choose between two `Stuff`; use `if`.
- Things that stand on the floor of `stage` end at its height. What lies below is seen in front of the shadow, as if it floated.
- **Bent and stretched shapes** have wrong distances. Multiply the distance by 0.7 to 0.9 at the end of `map()`, or holes and stripes appear. A thing that is made `k` times as large: `map(p / k) * k`.
- **Keep the numbers together that belong to a pose.** Small functions such as `nest(k)` that lead from one pose to another by 0 to 1 make transitions easy: `doze` runs it up, `wake` down.
- Three or more sizes of shape, one colour that stands out, large round forms and small details in the face or at the edge: that is most of what makes such things look designed.
- 5 to 15 pictures a second are drawn. Try with `--clip` and few `--cells`.

## Canvas

```js
Scenes.name = {
  async init(r, help) { this.photo = help.pictures.balloon; },   // may be left out. This one is films/art/balloon.png
  draw(x, s) { },                                                // x: a 2D context in points, empty, for each picture anew
};
```

`Scenes.name` has the name of the setting `scene`. Besides time, `s` has:

| | |
|---|---|
| `W`, `H`, `px`, `params`, `colors`, `step`, `frame` | |
| `tube([[x, y, r], ...])` | A path for a limb, tail, neck or stem: a smooth line with its own thickness at every point |
| `blob([[x, y], ...])` | A path for a closed soft shape through points |
| `smooth(points)` | The points of such a line |
| `clay(x, path, color, [x, y, w, h], { light, shade, gloss, rim })` | Fills a shape as if it were round. The box lies around it. All options may be left out: `light` and `shade` are colours, `gloss` and `rim` go from 0 to 1 |
| `shadow(x, X, Y, rx, ry, strength)` | Where something stands |
| `glow(x, points, strength, y => {...})`, `blur(x, points, y => {...}, alpha)` | What the function draws, with light around it, or out of focus |
| `inside(x, path, y => {...})` | Draws only inside a shape |
| `glitter(x, strength, colors)` | Slow specks |
| `color(a, b, t, alpha)`, `mix`, `clamp`, `hash(i)` | Colours are mixed as light mixes |

`help` has `pictures`, which are all files in `films/art` by name, `picture(url)` for a data URL, which you have to `await`, `board(w, h)` for a canvas of your own, and `glScene(text, r, W, H, k)` for a shader as a part of the picture. Instead of `draw` a scene may have `canvas(s)` that hands back a finished canvas, for example from a WebGL library that you add yourself.

Shared code: `"scripts": ["scripts/shapes.js"]` at the top of `recipes.json`, paths in `films/`. They run before the scenes.

Build figures from tubes and blobs, not from outlines that you calculate: those fold where the figure bends.

## Light, edges and size

- **See-through on every ground.** A sheet shows black, white, a photo and squares. Glow and light that is only added disappears on white. A white thing needs a shaded side, a dark one a rim of light. Shadows are half clear and dark, never grey paint.
- **Shadows and glow end before the picture does.** Leave a tenth of the picture free around everything, also in a jump.
- **Bytes.** The encoder pays for what changes and for what is fine. Grain, glitter all over and noise are expensive; still parts, soft shapes and large plain areas are nearly free. A clear film costs less than a full one.
- **Steps in dark gradients**: `grain` 0.05, or `quality` 20, or a gradient that covers a larger range of colours.
- **Pixels.** Up to 1920 x 1088 with the mask is what all phones decode. `gertie info` shows the size with the mask. 200 points at scale 3 are plenty for an object.

## Variants, steps, pictures

- `"variants": { "day": {}, "night": { "colors": [...] } }` makes `name-day.mp4` and `name-night.mp4`. A variant may change any setting.
- `"steps": 30` makes `name-1.mp4` to `name-30.mp4`. The scene reads `step_` or `s.step`, for something that changes from day to day. `gertie make name 1-5` makes some of them.
- `"scene": "picture", "picture": "art/photo.jpg"` makes any picture into a film: it settles in, then breathes slowly.

## When something is refused

| Message | Cause |
|---|---|
| `idle -> wave jumps: 41 of 255 around 60% from the left ...` | The two do not meet. A one-off that has not come back, a steady movement without whole rounds, a clip that is no whole beat, or something that depends on `at` in one clip and not in the other. `look` is a little stricter than `make` and says so when a join is only close to the limit |
| `the beat is 0.5 s` (note) | The lengths of the clips have only that in common. Set `beat`, and lengths that fit |
| `nothing moves in idle` (note) | Fine for a still that is meant to be one |
| `in hop the picture changes at once after 0.4 s` (note) | A `floor`, `mod` or `fract` that shows, or a thing that appears from one picture to the next |
| `the scene leaves parts empty, and they are black now` (note) | `"seeThrough": true` is missing, or the ground is not drawn everywhere |
| `the scene does not compile` | The line is that of your file |
| `is 3 s, no whole number of beats` (note) | A steady movement will turn round or jump where that clip begins. Change the length, or `beat` |
| `Chrome lost the graphics chip` | Too heavy: `samples` 1, a smaller `scale`, fewer steps in loops, a `hull` |

`look` first, always: it draws only a few pictures of each clip and judges the joins from them, in seconds. `make` draws every picture before it can judge.

A film that was refused is kept in `films/look/name-refused.mp4`: `gertie sheet name-refused` shows it.
