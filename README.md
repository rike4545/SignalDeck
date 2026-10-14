# SignalDeck

SignalDeck is a SwiftUI news reader for iOS. This version merges the former RiverheadLocal app into
SignalDeck:

- **Riverhead-first headlines** – sections, community desk, meeting notes, widget, breaking-news alerts,
  ad-free subscription (from RiverheadLocal).
- **Story stacks** – bring-your-own RSS/Atom sources grouped into regional stacks, with feed discovery,
  OPML import/export, source health and back-off, and a shareable briefing (the original SignalDeck).

## Layout

| Path | What it is |
| --- | --- |
| `SignalDeck/` | App target (headline feed, sections, community, notes, settings) |
| `SignalDeck/Stacks/` | Former SignalDeck code: SwiftData sources + headlines, stacks, reader, briefing |
| `SignalDeck/ContentPolicy.swift` | Publisher-respect rules enforced for every feed path |
| `SignalDeck/Accessibility.swift` | System-accessibility bridge, announcements, non-color status badges |
| `SignalDeckWidget/` | Home Screen widget |
| `SignalDeckTests/`, `SignalDeckUITests/` | Unit tests and accessibility-audit UI tests |
| `docs/` | Content policy, accessibility notes, feature ideas |

## Requirements

Xcode 26 or later, iOS 26.2 or later. Open `SignalDeck.xcodeproj`, choose a development team, run the
`SignalDeck` scheme. Dependencies (Firebase, Google Mobile Ads) resolve through Swift Package Manager.

## Identifiers

Bundle ID `Me.SignalDeck` (widget `Me.SignalDeck.widget`), App Group `group.Me.SignalDeck.shared`,
URL scheme `signaldeck://`, widget kind `SignalDeckWidget`, subscription products
`com.signaldeck.adfree.monthly` and `com.signaldeck.supportlocaljournalism.monthly`.

The RiverheadLocal app is discontinued; its features live on here. See
[docs/RELEASE_CHECKLIST.md](docs/RELEASE_CHECKLIST.md) for the setup that must be done in Apple, Firebase
and AdMob consoles before this builds and ships under the SignalDeck App Store record.

## Docs

- [Release checklist](docs/RELEASE_CHECKLIST.md) – console setup before shipping
- [Content policy](docs/CONTENT_POLICY.md) – how SignalDeck avoids free-riding on publishers
- [Accessibility](docs/ACCESSIBILITY.md) – what is supported and how to test it
- [Feature ideas](docs/FEATURE_IDEAS.md) – suggested next features
