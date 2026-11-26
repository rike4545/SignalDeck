# AGENTS.md

Instructions for coding agents working on SignalDeck. Design agents: read [`DESIGN.md`](DESIGN.md).
Writing UI text, store copy or docs: read [`docs/COPY.md`](docs/COPY.md).

## What this is

A SwiftUI news reader for iOS 26+ (iPhone and iPad). It starts local (Riverhead and North Fork headlines) and
works with any RSS or Atom source the reader adds, grouping the same story from several outlets into a stack.
Free and supported by AdMob ads. It has no subscriptions and no accounts. Bundle ID `Me.SignalDeck`.

## Layout

- `SignalDeck/` app target. `SignalDeck/Stacks/` is the stacks feature (SwiftData models, feeds, screens).
- `SignalDeckWidget/` widget. `SignalDeckTests/` unit tests (Swift Testing). `SignalDeckUITests/` XCUITest audits.
- `docs/` policy, accessibility, ads, release and store copy. `scripts/` helper scripts.
- The Xcode project uses synchronized folders: a new `.swift` file placed under `SignalDeck/` joins the app target
  without editing `project.pbxproj`.

## Build environment: read this first

Agents usually run on Linux and **cannot compile this project**. So:

- Never say a change "builds" or "works". Say it was checked statically and is unverified until built in Xcode.
- Syntax-check every changed file with a Swift toolchain when one is available: `swiftc -parse File.swift`.
- Check imports by hand. The project enables member import visibility, so a file must import what it uses:
  `import Combine` for `ObservableObject`, `@Published` or `.sink`; `import Observation` for `@Observable` or
  `@Environment(SomeObservable.self)`; `import SwiftData` for `@Model` and `@Query`; `import UIKit` for `UI*` types.
- Default actor isolation is `MainActor`. Mark pure helpers `nonisolated` per member (not on the whole type).
- When Xcode errors come back, fix the cause and look for the same mistake in sibling files.

## Rules that are easy to break

1. **Publisher respect** (`docs/CONTENT_POLICY.md`, `SignalDeck/ContentPolicy.swift`): headline, source, date and
   link only. Never store or show excerpts or images, never scrape pages, never rewrite stories.
2. **Ads** (`docs/ADS.md`): AdMob only, labeled, between content, never pinned. Ads must not load before consent
   (`ConsentManager`, surfaced as `AppExperienceStore.canShowAds`).
3. **Accessibility** (`docs/ACCESSIBILITY.md`): read contrast, motion and color settings through
   `appSettings.effectiveHighContrast`, `.effectiveReduceMotion` and `.needsNonColorCues`, not the raw toggles.
   New interactive rows need a VoiceOver label and the custom actions their swipe actions have.
4. **Design**: tokens from `BrandTheme`, components from `StacksComponents.swift`. No hard-coded colors.
5. **Strings**: every user-visible string has an English and a Spanish entry in `SignalDeck/*.lproj`.
6. **Identifiers** are fixed: bundle `Me.SignalDeck`, App Group `group.Me.SignalDeck.shared`, scheme `signaldeck://`.

## Checks to run before pushing

```bash
for f in $(git ls-files -m -o --exclude-standard | grep '\.swift$'); do swiftc -parse "$f"; done
python3 scripts/copy-lint.py          # user-facing text: exits 1 on ban-level findings
```

## App Store limits

Subtitle 30 characters, promotional text 170, keywords 100, description 4000. Count with `python3 -c 'print(len(...))'`
and print the count; `docs/APP_STORE_COPY.md` is the source of truth.

## Git

Work on the branch you were given. After pushing, give the user the commands to sync their Mac:
`git fetch origin && git checkout <branch> && git pull origin <branch>`, and name the pull request.
