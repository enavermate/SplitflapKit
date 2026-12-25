# Changelog

## [0.6.0](https://github.com/enavermate/SplitflapKit/compare/0.5.3...0.6.0) — 2026-12-25

### Added

- `SplitflapText`: a `Text` with a board over it only while it changes, for screens with many words.
  The new text takes its room at once, so its neighbours never move, and every letter turns
  in its own place: nothing shifts when the turn starts or ends. It wraps like a `Text`; a new text that
  takes several lines changes at once
- `.splitflapStartingText(_:)` and `startingText`: the text the first show turns from, instead of an
  empty board; `multilineTextAlignment` says where a text of another width is held
- `.splitflapLoading(_:words:every:)`, `loadingWords` and `loadingWordDuration`: your own words while
  loading, each turning into the next, and the pace of the loading words
- `maxTotalStagger`, also in `.splitflapTiming`: a long change takes a shorter `stagger`, so it
  settles about as soon as a short one
- `.splitflapScalesFont(_:)`: false keeps the font at its own size whatever Dynamic Type says

### Changed

- `flip`, `scramble` and `uniform` cells take their new width while the letters turn; nothing moves
  sideways once they have stopped

### Fixed

- Loading words shorter than the text on the board show too, instead of the text standing still
- `reel` and `roll` keep the font's kerning: «Tomate» no longer stands 2 pt wider than its label
- At rest the tops of accents and the bottoms of letters like «g» no longer stay faded; a settled
  board looks exactly like a label, and costs less to draw
- iOS 17 and later: an animation around a board, a fade for one, no longer ends its text in "…" and
  cuts the turn short

## [0.5.3](https://github.com/enavermate/SplitflapKit/compare/0.5.2...0.5.3) — 2026-10-06

- Maintenance only: nothing a consumer of the package sees changed

## [0.5.2](https://github.com/enavermate/SplitflapKit/compare/0.5.1...0.5.2) — 2026-10-06

### Added

- Recipes in the README and the documentation: a departure board, prices, a clock, loading words
  instead of a skeleton, custom alphabets, list rows, callbacks, UIKit and the planner

## [0.5.1](https://github.com/enavermate/SplitflapKit/compare/0.5.0...0.5.1) — 2026-10-05

### Fixed

- The demo app builds with Xcode 16 too

## [0.5.0] — 2026-10-05

### Added

- `Splitflap` for SwiftUI and `SplitflapView` for UIKit: departure-board text played by Core
  Animation, on iPhone and iPad (iOS and iPadOS 15+) and the Mac through Mac Catalyst
- Four transitions: `.reel()` (default), `.roll()`, `.flip(surface:)` and `.scramble`; direction for
  `reel` and `roll`
- Cell widths `natural` and `uniform`, with a dense default for `.flip` and `.scramble`; tabular
  digits by default
- Alphabets by script: Latin, Cyrillic, Greek, Armenian, Georgian, the Indic and Southeast Asian
  scripts, the kana and many numeral systems, or custom letters; any other character changes in one
  step
- Changes mid-flight continue from where every cell is
- Loading words while data loads, with a fixed length or a range
- Dynamic Type, Reduce Motion, VoiceOver, `…` truncation like a one-line label
- `SplitflapPlanner`: the planner as plain Swift, plan for plan the same as react-native-splitflap's
