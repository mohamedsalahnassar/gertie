# Films in an iOS app

iOS 15 and later. Swift Package: `https://github.com/mohamedsalahnassar/gertie`, product `Gertie`. In a `Package.swift`:

```swift
.package(url: "https://github.com/mohamedsalahnassar/gertie", from: "1.0.0")
```

## Show a film

```swift
import Gertie

struct Header: View {
    @State private var film: GertieFilm?
    var body: some View {
        GertieFilmView(film)
            .aspectRatio(1.95, contentMode: .fit)
            .task { film = try? await GertieFilm.open(Bundle.main.url(forResource: "gertie", withExtension: "mp4")!) }
    }
}
```

UIKit:

```swift
let header = GertieView()
header.film = try await GertieFilm.open(url)   // set another one to swap it, nil to take it away
header.onError = { log($0) }                   // its still picture stays on the screen
header.isActive = false                        // while something covers it or it is scrolled away
```

`GertieFilm.open` throws when the file is damaged, was made for a newer version, or names frames that are not there. **Assign only what was opened**, and the old film stays when the new one is bad.

`film.ink` is `.light` or `.dark`: the colour of text on the film. For films with clear parts under the text, the app's own background decides.

## From a server

```swift
let cache = GertieCache()
let film = try await cache.film(from: url, sha256: "...")   // from the server, or from the phone if it is there
```

The checksum should come with your configuration over https. It decides which file is accepted. At the next start use `cache.film(sha256:)` first, so the header is there before the network is.

## By itself

It stops decoding off the window and in the background, and shows the still picture with Reduce Motion and in Low Power Mode. It is hidden from VoiceOver and lets touches through.

It cannot know that it was scrolled away inside a scroll view. Tell it with `isActive`:

```swift
GertieFilmView(film, isActive: !scrolledAway)
```

## Worth knowing

- From iOS 26 a scroll view blurs what lies under the status bar. For a film at the top of the page use `.scrollEdgeEffectHidden(true, for: .top)`.
- `gravity` is `.resizeAspectFill` unless you change it.
- For a layer tree of your own there is `GertiePlayer`, with a `layer`.
- The simulator shows whether it works, not how fast it is. Measure on the oldest phone you support.
- The package has a privacy manifest. It collects nothing; `GertieCache` reads the dates of its own files, and that is declared.
