# Films in an iOS app

iOS 15 and later. Swift Package `https://github.com/mohamedsalahnassar/gertie`, from version 2.0.0, product `Gertie`. In a `Package.swift`:

```
.package(url: "https://github.com/mohamedsalahnassar/gertie", from: "2.0.0")
```

Put the mp4 into the app target, or load it from a server. Do not put it into an asset catalog.

## SwiftUI

```swift
import SwiftUI
import Gertie

struct SendingView: View {
    let sent: Bool, close: () -> Void
    @State private var film: GertieFilm?

    var body: some View {
        GertieFilmView(film, timeline: sent ? "done" : "work")
            .onCue { name in if name == "pop" { UINotificationFeedbackGenerator().notificationOccurred(.success) } }
            .onEnd { name in if name == "done" { close() } }
            .aspectRatio(film?.size ?? CGSize(width: 1, height: 1), contentMode: .fit)
            .frame(width: 200)
            .task { film = try? await GertieFilm.open(Bundle.main.url(forResource: "send", withExtension: "mp4")!) }
    }
}
```

`timeline` says what should play now. When it changes, the film goes there as soon as the clip that is playing has ended.

- `.onTimeline`, `.onClip`, `.onCue`, `.onEnd` and `.onError` belong to `GertieFilmView`, so they come **before** `.frame`, `.aspectRatio` and other modifiers.
- `timeline` is what you asked for last, not where the film is. If the file goes on by itself (`"tap": ["wave", { "go": "rest" }]`), it still says `"tap"`, and another tap changes nothing. **To play the same once more, count `replay` up.**
- A new film begins with `timeline`, or with `main` if it has none of that name.

```swift
struct Mascot: View {
    let film: GertieFilm?
    @State private var taps = 0

    var body: some View {
        Button { taps += 1 } label: {
            GertieFilmView(film, timeline: taps == 0 ? "main" : "tap", replay: taps)
                .frame(width: 180, height: 180)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Wave to the crab")
    }
}
```

The film itself lets touches through, therefore the `contentShape`.

## UIKit

```swift
import UIKit
import Gertie

final class UploadController: UIViewController {
    private let film = GertieView()

    override func viewDidLoad() {
        super.viewDidLoad()
        film.frame = CGRect(x: 40, y: 120, width: 200, height: 200)
        view.addSubview(film)
        film.onEnd = { [weak self] name in if name == "done" { self?.dismiss(animated: true) } }
        film.onError = { error in print(error) }                  // the still picture stays on the screen
        Task { film.film = try? await GertieFilm.open(Bundle.main.url(forResource: "send", withExtension: "mp4")!); film.play("work") }
    }
    func uploaded() { film.play("done") }
}
```

| | |
|---|---|
| `film` | Another one swaps it and starts with `main`. The picture of the old one stays until the new one is ready, unless the view is out of sight. `nil` takes the film and its picture away at once |
| `play(name, now: false)` | Another timeline. `false` as an answer: there is no film, or it has none of this name |
| `show(film, timeline:, replay:, now:)` | Both in one, and it may be called as often as you like. For cells |
| `onTimeline` `onClip` `onCue` `onEnd` `onError` | All are called on the main thread, and never before the call that caused them has returned |
| `timeline` | What is playing, or played last |
| `gravity` | `.resizeAspectFill` unless you change it |
| `isActive` | `false` while something covers the film. In SwiftUI: `GertieFilmView(film, isActive: !covered)` |
| `readings` | Seconds to the first picture, pictures shown, pictures that came late, clips |

Without constraints for the size the view takes that of the film: a pixel of the film is a pixel of the screen.

`GertieFilm.open` takes a file or `Data`. It throws a `GertieError` when the file is damaged, was made for a newer version, or names frames that are not there. `localizedDescription` says why in a plain English sentence, for logs. **Assign only what was opened**, and the old film stays when the new one is bad. `film.timelines` lists what it can play. `film.ink` is `.light` or `.dark`, the colour of text that can be read on the film. For films with clear parts under the text, the background of the app decides.

## From a server

```swift
func header(_ url: URL, _ sum: String) async throws -> GertieFilm {
    try await GertieCache().film(from: url, sha256: sum)      // from the phone if it is there, else from the server
}
```

The checksum should come with your configuration, over https. It decides which file is accepted. `films/films.json` has it for every film. The cache keeps the last three films and takes files up to 12 MB; `GertieCache(keep:most:)` has other limits. `film(sha256:)` never asks the network, so at the next start the film is there at once.

## By itself

- It rests, and decodes nothing, when it is off the window, scrolled away, or the app is in the background, and goes on where it was. That something covers it, such as a sheet, it cannot know: tell it with `isActive`.
- With **Reduce Motion** and in **Low Power Mode** nothing moves. A still picture stands for each timeline, and the cues and the end are reported at once, so an app that waits for `done` goes on. Do not count on seconds having passed. If you answer such a report with a `play`, from inside the callback or up to 0.1 seconds after it (SwiftUI passes changes on that late), the next cues and the next end are held back for as long as the timeline would have taken, at least 1 second.
- It is hidden from VoiceOver. Say in the app what the film shows.

## Worth knowing

- **`now`** cuts at once. Without it the answer takes as long as the rest of the clip.
- From iOS 26 a scroll view blurs what lies under the status bar. For a film at the top of the page use `.scrollEdgeEffectHidden(true, for: .top)`.
- For a layer tree of your own there is `GertiePlayer`: `load`, `resume`, `pause`, `stop`, `play` and a `layer`. `onReady` says that the first picture is there, also before `resume`. It does not look after visibility or Reduce Motion. It also works on macOS 13.
- `GertieView` cannot be made in a storyboard.
- The simulator shows whether it works, not how fast it is. Look at `readings.late` on the oldest phone that you support.
- The package has a privacy manifest. It collects nothing; `GertieCache` reads the dates of its own files, and that is declared.

**Nothing on the screen?** The film is `nil` (print what `open` throws), or the view has no size. **Only a still?** Reduce Motion or Low Power Mode is on, or `isActive` is false. **`play` does nothing?** It returned `false`: there is no film yet, or look at `film.timelines`.
