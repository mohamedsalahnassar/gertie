# Drawing a film

1. [Settings of a recipe](#settings-of-a-recipe)
2. [Time, and why loops jump](#time-and-why-loops-jump)
3. [A scene in GLSL](#a-scene-in-glsl)
4. [A scene on a canvas](#a-scene-on-a-canvas)
5. [Variants and steps](#variants-and-steps)
6. [When something is refused](#when-something-is-refused)

## Settings of a recipe

`defaults` applies to all films, then come the film's own settings, then those of the variant. An unknown setting is an error, so a typing mistake does not go unnoticed.

| Setting | Default | |
|---|---|---|
| `title`, `note` | | For people |
| `scene` | | Name of the file in `films/scenes`, or `"picture"` |
| `size` | `[390, 200]` | In points, as the app will show it |
| `scale` | `3` | Pixels to a point. Width x scale must be even, height x scale a multiple of 4 |
| `opening` | `5` | Seconds of the intro, 0.5 to 10, or `false` |
| `loop` | `24` | Seconds of the loop, 3 to 30, or `false` to stay on the last picture |
| `pace` | `1` | 0.5 is half as fast |
| `colors` | | Up to six `"#rrggbb"`. `col[0]` in GLSL, `s.colors[0]` in a canvas |
| `params` | | Numbers of your own. In GLSL they are uniforms with the same name |
| `fade` | none | `{"from":140,"to":198}`: solid above `from`, gone below `to`, in points. `false`: solid |
| `seeThrough` | `false` | Empty parts of the drawing become clear in the app |
| `mask` | | A picture in `films/`, white for solid, for a shape of your own |
| `edge` | `"#000"` | Colour far from anything drawn, with `seeThrough`. Nobody sees it |
| `camera` | | `{"zoom":1.2,"x":0,"y":-10}` |
| `grade` | | `{"hue":0,"saturation":1,"brightness":1,"contrast":1}` |
| `quality` | `26` | Lower is finer and larger |
| `ink` | measured | `"light"` or `"dark"`: text that can be read on the film |
| `clock` | `12` | The second at which the loop begins on the scene's clock. Another number gives another arrangement |
| `picture` | | With `"scene": "picture"`: a file in `films/`. It settles in, then breathes slowly |
| `variants`, `steps` | | See below |

## Time, and why loops jump

A loop is seamless only if every single movement has come back to its start when it ends. The clock `T` runs through intro and loop without a stop; what counts is that each movement makes a whole number of rounds in one loop. The helpers take the speed you wish for and use the nearest one that fits.

| Helper | For | Example |
|---|---|---|
| `spin(w)` | Turning. `w` in radians a second | `p = rot(spin(.2)) * p` |
| `sway(w, ph)` | Back and forth, -1 to 1 | `x += 6. * sway(.5, 1.)` |
| `pulse(seconds, ph, sharp)` | Swells and fades, 0 to 1 | `glow *= pulse(6., .3, 4.)` |
| `drift(p, v)` | Noise that streams (GLSL only) | `drift(p * .02, vec2(.1, 0.))` |
| `phase` | 0 to 1 once in a loop, for one event in a loop | `ease(phase * 5.)` |
| `open` | 0 to 1 over the intro, then 1 | `alpha = ease(open * 2.)` |

What goes wrong most often:

- `sin(T * 1.3)` or `s.t` or `Math.random()`. Use the helpers, and `h1`, `h2` or `s.hash` for chance.
- A position from `phase` that ends elsewhere, such as `x = phase * width`. Let it leave the picture, or wrap: `fract(phase + offset)`.
- An angle multiplied after `spin`: `2.5 * spin(.2)` is no whole round. Write `spin(.5)`.
- Something that only `open` moves and that has not arrived at 1 with speed 0: the intro then stops with a jerk. Use `ease(open)`.

## A scene in GLSL

One function. `p` is in points, `0,0` at the top left, y down. It returns the colour and how solid the point is.

```glsl
// films/scenes/balloon.glsl
vec4 scene(vec2 p) {
  vec2 c = vec2(size.x * .5 + 9. * sway(.7, 0.) * wind, mix(-60., 92., ease(open)));
  float d = length((p - c) * vec2(1., .8)) - 34.;
  float body = smoothstep(.5, -.5, d), glow = exp(-max(d, 0.) / 22.) * (.5 + .2 * pulse(5., 0., 2.));
  vec3 light = mix(col[1], col[0], body * (.6 + .4 * drift(p * .07, vec2(0., -.6))));   // light climbs through it
  return vec4(light, max(body, glow));
}
```

The light is `drift`, not `noise(p + T)`: noise never comes back to where it was, so it would jump. `look` cannot show such a jump, `make` finds it.

There: `size`, `px` (pixels to a point), `col[6]`, `step_`, your `params`, `sat`, `ease`, `rot(angle)`, `h1`, `h2`, `noise`, `glitter(p)` (slow white specks, add it to the colour), `TAU`. For sharp edges use `smoothstep(.5, -.5, distance)`: half a point on both sides.

Keep loops short. There is no real time limit, but 100 steps per pixel make a film take minutes.

## A scene on a canvas

Better for figures, type and anything with outlines.

```js
// films/scenes/balloon.js
Scenes.balloon = {
  async init(r, help) { this.photo = help.pictures.balloon; },   // films/art/balloon.png
  draw(x, s) {                                                   // x: a 2D context in points, already empty
    x.translate(s.W / 2 + 9 * s.sway(.7) * s.params.wind, s.H * .46 * s.ease(s.open));
    x.rotate(.06 * s.sway(.5, 1));
    x.drawImage(this.photo, -40, -50, 80, 100);
  },
};
```

`s` has `W`, `H`, `open`, `phase`, `L` (seconds of the loop), `step`, `params`, `colors`, `spin`, `sway`, `pulse`, `ease`, `clamp`, `hash(i)` and `glitter(x, strength, colors)`. `help` has `picture(src)`, `pictures`, `board(w, h)` for a canvas of your own, and `glScene`. A scene may have `canvas(s)` instead of `draw` and hand back a finished canvas of size x scale, for instance one from `glScene` or a WebGL library.

Shared code: list files under `"scripts": ["scripts/shapes.js"]` at the top of `recipes.json`. They run before the scenes.

For a figure made of parts, draw rows of discs along a smooth line, as `films/scenes/gertie.js` in the repository does. Outlines made from offsets fold where the line bends.

## Variants and steps

- `"variants": {"day": {}, "night": {"colors": [...]}}` makes `name-day.mp4` and `name-night.mp4`. A variant may change any setting.
- `"steps": 30` makes `name-1.mp4` to `name-30.mp4`. The scene reads `s.step` or `step_`, for something that changes from day to day. `G make name 1-5` makes some of them.

## When something is refused

| Message | Cause |
|---|---|
| the loop jumps where it starts again | A movement without whole rounds. See above |
| the intro jumps into the loop | Something depends on `phase` or `open` and is not the same at both sides |
| something jumps ... s into the loop | A `floor`, `mod` or `fract` that shows, or a thing that appears at once |
| nothing moves in the loop | Everything hangs on `open` |
| ... MB, the limit is 5 MB | Raise `quality`, shorten the loop, less fine noise |
| more than older phones can decode | A smaller `size` or `scale` |

A refused film is kept in `films/look/` so that you can see what is wrong.
