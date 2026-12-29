# Clips and timelines

1. [The steps](#the-steps)
2. [How fast a film answers](#how-fast-a-film-answers)
3. [What joins what](#what-joins-what)
4. [Beats](#beats)
5. [Chance](#chance)
6. [States, one-offs and names](#states-one-offs-and-names)
7. [Cues, ends and stills](#cues-ends-and-stills)
8. [Plans for common uses](#plans-for-common-uses)

A **clip** is a part of the film with a name. It lies in the file once, however often it is played, so repeating costs nothing. A **timeline** is a list of steps. `main` is required and starts by itself.

## The steps

| Step | What it does |
|---|---|
| `"wave"` | Plays the clip once |
| `{ "play": "idle", "times": 3 }` | Three times. `[2, 4]`: two to four times, by chance. `"forever"`: until the app asks for something else |
| `{ "play": "idle", "speed": 0.5 }` | Half as fast. 0.1 to 4 |
| `{ "repeat": [ steps ], "times": 2 }` | A list again. Without `times`: for ever. May lie inside another one |
| `{ "pick": [ steps ] }` | One of them, by chance |
| `{ "hold": 1.5 }` | The last picture stays for so many seconds. `[1, 4]`: by chance between |
| `{ "go": "rest" }` | On to another timeline. What comes after it in the list is never reached |

When the list is at its end, the timeline ends: the last picture stays, and the app hears `onEnd`. `times` belongs to `play` and `repeat` only, `speed` to `play` only.

## How fast a film answers

`play("done")` waits until the clip that is playing has ended, so that nothing is cut. On average that is half a clip, at worst a whole one. `times` does not make it longer: each round is a new chance to leave.

| The film is in | A clip of 1 s | 2 s | 4 s |
|---|---|---|---|
| answers after, on average | 0.5 s | 1 s | 2 s |

- **Waiting for the app** (sending, loading, thinking): 1 to 2 seconds. The work is over, and the person should see it.
- **Nobody is waiting** (a mascot at rest, a sky): 2 to 4 seconds. Longer clips look less like a pattern.
- **An event inside a state** (a look round, a gull): as long as it needs, but remember that the answer waits for it too.
- `speed` counts: a clip of 2 seconds at half speed takes 4.
- During a `hold` there is nothing to finish, so the answer comes at once. A state made of a short movement and a hold is quick, and nothing is decoded while it holds: `{ "repeat": ["fidget", { "hold": [2, 6] }] }`.

`play("done", now)` cuts in at once, in the middle of a movement. It is right when

- the answer must not wait: a finger is on the screen, a sound plays with it;
- the film is far from the pose where the clip begins anyway, and the new clip begins with a strong movement that hides the cut, or
- the view is covered or faded at that moment.

A better way than `now`, when a tap has to feel quick: shorter resting clips.

## What joins what

A join is smooth when the last picture of one clip is followed by the first of the next as if they had been drawn one after another. So every clip has a pose where it begins and one where it ends.

**The home pose.** All clips of a state begin and end in it. Then they can follow one another in any order, and one-offs can start from any of them. This is how `idle`, `blink`, `look` and `wave` of a mascot work, and it needs no transitions.

**Another state has another home.** Asleep, page two, night. The way there and back is a clip each: `doze` (awake to asleep), `wake` (asleep to awake). With three pages in a row that is four ways: `to_two`, `to_three`, `back_two`, `back_one`. Do not draw ways that the app never takes.

**A one-off has a way out.** Either it returns to a home pose (`wave`, then `go` to `rest`), or it stays (`done`, end). If the app shows it again later, it also needs a way back from there (`reset`), or the app starts again with `now`.

**A timeline cannot ask where the film is.** `tap` begins with the clip `wave`, whatever was there before. If the film may be asleep when somebody taps, the app has to call `wake` and not `tap`. So keep the number of homes small, and let the app remember in which one the film is.

The tool measures all joins inside the timelines, and a jump there is a fault. For the ones that only `play()` can cause it writes a note, such as `sleep: jumps after think`. Read them against what the app can really do.

## Beats

Small movements such as breathing, floating and shining go on through all clips. They join only if they are at the same point at the end of every clip. So there is one **beat**, and each of these movements makes whole rounds in it.

- Choose the beat first: 1 second is quick, 2 is normal, 4 is calm. Then give all clips whole beats: 2, 4 and 6 with a beat of 2.
- Without `beat` the tool takes the longest time that fits into every clip after the first one. Clips of 2, 3 and 4 seconds have a beat of 1 second, so everything moves fast. The tool says so when the beat is under a second.
- The first clip may have any length if nothing leads back into it. Clocks are aligned at the end of a clip.
- A clip that ends the film, or that has no steady movement in its last picture, need not be a whole beat either. The tool writes a note when it could matter.

## Chance

- `pick` never takes the same one twice in a row. So **with two options it takes turns**: `{ "pick": ["gull", "idle"] }` shows the gull every second time. Three or more make a real surprise.
- Every option is as likely as the others. More likely: put it in twice. Rarer: put it in a pick of its own, `{ "pick": ["blink", "look", { "pick": ["yawn", "sneeze"] }] }`.
- An option may be a list: `{ "repeat": ["left", "right"], "times": 1 }`.
- `times: [2, 4]` before the pick makes the rhythm uneven. This does more than a fourth event.
- An event that people notice, such as a jump, gets tiring after a few times. Put 10 seconds or more of calm between two of them. A blink may come every 4 seconds.

A good state at rest: `{ "repeat": [{ "play": "idle", "times": [1, 3] }, { "pick": ["blink", "look", "stretch"] }] }`.

## States, one-offs and names

Give timelines the names of what happens in the app, not of what is seen: `work`, `done`, `fail`, not `spin`, `green`. Then another film can take its place without new code. Usual names:

`main` (starts by itself), `rest`, `work`, `done`, `fail`, `tap`, `leave`, `sleep`, `wake`

Names of timelines, clips and cues begin with a letter and have only letters, digits, `_` and `-`, at most 64.

- Put the resting state into a timeline of its own, `rest`, and let `main` and the one-offs `go` there. Otherwise the app that wants to go back to rest would have to call `main`, and gets the opening once more.
- A timeline may be there only for others to `go` to.
- The app always calls what it wants to see next. It does not need to know how the film gets there.

## Cues, ends and stills

**Cues** are names for frames. The app hears `onCue("pop")` each time that frame is shown. Use them for a sound or a tap of the phone that has to fit the picture, to put the app's content behind a splash screen that opens, or to change a number under the film. One cue may have several moments: `"tick": [["think", 0.5], ["think", 1.5]]`.

**The end** comes when a timeline has no steps left. One that repeats for ever or goes to a state never ends, also when it only waits: `{ "repeat": [{ "hold": 1 }] }` keeps the picture until the app asks for something else. So `done` that the app waits for must end, and must not `go` to `rest`; if it does, use a cue.

**Stills** are the pictures for people who switched off movement, and for the battery saver. Then the film is a row of still pictures: one for each timeline that the app asks for. The cues on the way and the end are reported at once. Only when the app answers such a report with a `play`, at once or up to 0.1 seconds later, do the next cues and the next end come after its usual time, at least 1 second, so that a chain of timelines does not race through. Where chance decides, the first option counts, so put a cue the app waits for not into a `pick`.

Without `stills` it is the beginning of the first clip that repeats for ever, or the last picture. That is right for most states. Say it yourself when that picture is empty or in mid-movement: `"stills": { "tap": ["wave", 0.6], "done": ["done", 2] }`.

## Plans for common uses

Lengths in seconds. Take them as a beginning, not as a rule.

### Loader that ends well

```json
{ "beat": 1.2,
  "clips": { "round": 1.2, "near": 1.2, "done": 2.4, "fail": 2.4 },
  "timelines": {
    "main": [{ "repeat": [{ "play": "round", "times": [1, 3] }, "near"] }],
    "done": ["done"], "fail": ["fail"] },
  "cues": { "pop": ["done", 1.4] } }
```

The work decides how long `main` plays. `done` and `fail` begin where `round` ends. The app closes the sheet at the end of `done`. If the work often takes less than half a second, show the film only after that time.

### Button or tile that can be used again

As above, with a state before it: `"main": [{ "go": "rest" }]`, `"rest"`: a small movement and a long `hold`, `"work"`: a clip `go` from rest into the round, then the round, and `"reset"` and `"back"`: ways from done and from failed to rest.

### Mascot

```json
{ "beat": 2,
  "clips": { "hello": 3, "idle": 2, "blink": 2, "look": 4, "wave": 2, "ponder": 2, "think": 2, "aha": 2, "doze": 4, "sleep": 4, "wake": 2 },
  "timelines": {
    "main":   ["hello", { "go": "rest" }],
    "rest":   [{ "repeat": [{ "play": "idle", "times": [1, 3] }, { "pick": ["blink", "blink", "look"] }] }],
    "tap":    ["wave", { "go": "rest" }],
    "think":  ["ponder", { "play": "think", "times": "forever" }],
    "answer": ["aha", { "go": "rest" }],
    "sleep":  ["doze", { "play": "sleep", "times": "forever" }],
    "wake":   ["wake", { "go": "rest" }] } }
```

Begin with `hello`, `idle`, `blink`, `wave`. The rest can come later, without a change in the app.

### Onboarding

One film for all pages, and not one for each: the pieces of page one become page two, which is what people remember.

```json
{ "beat": 2,
  "clips": { "enter": 2, "one": 2, "to_two": 2, "two": 2, "to_three": 2, "three": 2, "back_two": 2, "back_one": 2 },
  "timelines": {
    "main":     ["enter", { "go": "at_one" }],
    "two":      ["to_two", { "go": "at_two" }],
    "three":    ["to_three", { "go": "at_three" }],
    "back_two": ["back_two", { "go": "at_two" }],
    "back_one": ["back_one", { "go": "at_one" }],
    "at_one":   [{ "play": "one", "times": "forever" }],
    "at_two":   [{ "play": "two", "times": "forever" }],
    "at_three": [{ "play": "three", "times": "forever" }] } }
```

Texts and buttons stay in the app. The film cannot follow the finger; it starts when the page has changed. A person may swipe on quickly. Once `to_two` has begun, `play("three")` is fine: it waits for the end of the way and goes on from page two. Before that, the later call would take the place of the earlier one, and the film would jump from page one to three. So let the app wait with the next `play` until `onTimeline("two")` has come. Short resting clips keep this wait short.

### Splash screen

```json
{ "beat": 2,
  "clips": { "open": 2, "idle": 2, "leave": 1.6 },
  "timelines": { "main": ["open", { "play": "idle", "times": "forever" }], "leave": ["leave"] },
  "cues": { "through": ["leave", 0.5] } }
```

The first picture is the plain colour of the system's launch screen, so that nothing flashes. `idle` waits for as long as the app needs to start. `leave` becomes clear; at `through` the content has to be there behind it, at the end the view goes away. Never hold people up for the sake of the opening: if the app is ready, call `leave`.

### Sticker or reaction

`"main": ["pop", "wiggle"]` ends and stays. In a chat with many of them, let them play once and again on a tap (`replay`), so that not ten films move at the same time.

### Background, header, scene

```json
{ "beat": 4,
  "clips": { "calm": 8, "gust": 4, "bird": 4, "boat": 8 },
  "timelines": { "main": [{ "repeat": [{ "play": "calm", "times": [1, 3] }, { "pick": ["gust", "bird", "boat"] }] }] } }
```

Slow and quiet where text lies on it. No opening, or a very short one: people see this screen every day. States such as `morning`, `evening` and `night` with ways between them turn it into something that belongs to the moment. With `fade` the lower edge melts into the page.

### Empty state

A mascot with a small vocabulary, or one object with a short event every 5 to 10 seconds: `["idle", { "hold": [4, 9] }]` in a `repeat`. With holds the phone does next to nothing. Add `leave` if the list can fill while the person looks.

### An existing video or gif

If it only repeats, `--loops` or `--close` is enough. If it has parts, look at it with `gertie sheet` after a first `bring`, find the frames where the movement comes to rest, and cut there: these are the home poses. See [tool.md](tool.md#films-from-elsewhere).
