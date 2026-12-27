# Philidor

A chess-learning app for iPhone, written in SwiftUI (iOS 17 and later).

- **Path**: seven worlds (Learn how to play, Checkmates, Tactics, Openings, Endgames, Legendary games, Master class) made of 51 lessons and 510 puzzles in blocks of five, harder from world to world. Every mistake costs a heart.
- **Play**: puzzle of the day, a game against the computer (three levels), two players on one phone, and a three-minute puzzle rush.
- **Profile**: rating, streak, progress in each world, saved puzzles.

There is no onboarding and no account. The offer shown when the hearts run out is a placeholder: no purchase is wired yet. Progress is saved on the device.

## Run it

Open `Philidor.xcodeproj` in Xcode 16 or later, choose an iPhone simulator, and press Run. To run on a phone, pick your team under Signing & Capabilities.

## Layout

| Folder | What it holds |
| --- | --- |
| `Philidor/Core` | Rules of chess, puzzles, lessons, progress, the computer opponent. Plain Swift with no interface code. |
| `Philidor/UI` | Colours, fonts, buttons, the chessboard. |
| `Philidor/Path`, `Philidor/Play`, `Philidor/Profile` | The screens of the three tabs. |
| `Philidor/App` | Entry point and the app's state. |
| `Philidor/Resources/content.json` | All lessons and puzzles. |
| `Tests/PhilidorCoreTests` | Tests of `Philidor/Core`. |

## Tests

`Philidor/Core` is also a Swift package, so its tests run without Xcode, on macOS or Linux:

```
swift test
```

They check the move generator against known move counts, that every puzzle can be solved, and that every lesson step can be completed.

## Credits

- Puzzles: the [Lichess puzzle database](https://database.lichess.org/#puzzles), public domain (CC0).
- Chess pieces: the "cburnett" set by Colin M.L. Burnett, from Wikimedia Commons, where it is offered under the BSD, GFDL and GPL licences.
- Font: Figtree, SIL Open Font License (see `Philidor/Fonts`).
