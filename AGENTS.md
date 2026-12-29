# For agents

- To make, change, export or integrate a film, follow `skills/gertie/SKILL.md`. Do not write an export or a player of your own.
- The format has one description: `skills/gertie/references/format.md`. The iOS library, the Android library and `gertie.cjs` all follow it. A change to the format changes all three, and the test films in `ios/Tests/GertieTests/Films` (made by `tests/make-films.sh`), which both libraries read in their tests.
- Tests: `swift test` for iOS and macOS, `cd android && ./gradlew :gertie:testDebugUnitTest` for Android, `node skills/gertie/scripts/gertie.cjs check` for the films.
- Samples: `cd ios/Sample && xcodegen generate`, and the module `:sample` in `android/`.
- Files in `films/files`, `films/posters`, `films/films.json` and `films/index.html` are made by the tool. Change `films/recipes.json` or `films/scenes` and run `make`.
