# Bobby

A chess-learning app for iPhone, written in SwiftUI (iOS 17 and later).

- **Path**: six worlds (Learn how to play, Checkmates, Tactics, Openings, Endgames, Legendary games) made of 51 lessons and 200 puzzles, with hearts.
- **Play**: puzzle of the day, a game against the computer (three levels), two players on one phone, and a three-minute puzzle rush.
- **Profile**: rating, streak, progress in each world, saved puzzles.

There is no onboarding, no account and no purchase yet. Progress is saved on the device.

## Run it

Open `Bobby.xcodeproj` in Xcode 16 or later, choose an iPhone simulator, and press Run. To run on a phone, pick your team under Signing & Capabilities.

## Layout

| Folder | What it holds |
| --- | --- |
| `Bobby/Core` | Rules of chess, puzzles, lessons, progress, the computer opponent. Plain Swift with no interface code. |
| `Bobby/UI` | Colours, fonts, buttons, the chessboard. |
| `Bobby/Path`, `Bobby/Play`, `Bobby/Profile` | The screens of the three tabs. |
| `Bobby/App` | Entry point and the app's state. |
| `Bobby/Resources/content.json` | All lessons and puzzles. |
| `Tests/BobbyCoreTests` | Tests of `Bobby/Core`. |

## Tests

`Bobby/Core` is also a Swift package, so its tests run without Xcode, on macOS or Linux:

```
swift test
```

They check the move generator against known move counts, that every puzzle can be solved, and that every lesson step can be completed.

## Credits

- Puzzles: the [Lichess puzzle database](https://database.lichess.org/#puzzles), public domain (CC0).
- Chess pieces: the "cburnett" set by Colin M.L. Burnett, from Wikimedia Commons, where it is offered under the BSD, GFDL and GPL licences.
- Font: Figtree, SIL Open Font License (see `Bobby/Fonts`).
