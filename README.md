<p align="center">
  <img src="docs/assets/banner.svg" alt="SignalDeck: local-first news, in stacks" width="100%">
</p>

<p align="center">
  <b>A news reader for iPhone and iPad that starts local and works with any source you follow.</b><br>
  Every story links back to the publisher. Free, no account, built to be accessible.
</p>

<p align="center">
  <img alt="Platform" src="https://img.shields.io/badge/platform-iOS%2026%2B-E12025?style=flat-square">
  <img alt="Swift" src="https://img.shields.io/badge/SwiftUI-SwiftData-F05138?style=flat-square">
  <img alt="Accessibility" src="https://img.shields.io/badge/accessibility-VoiceOver%20%C2%B7%20Dynamic%20Type-0C7C72?style=flat-square">
  <img alt="Languages" src="https://img.shields.io/badge/languages-English%20%C2%B7%20Espa%C3%B1ol-4A5A78?style=flat-square">
  <img alt="License" src="https://img.shields.io/badge/license-MIT-lightgrey?style=flat-square">
</p>

---

## What it is

SignalDeck brings two ideas together:

- **Start local.** Riverhead and North Fork headlines, sections for news, obituaries, traffic and weather, a community desk with meeting schedules and civic links, and a meeting-notes tool for public hearings.
- **Follow anything.** Add any RSS or Atom source and SignalDeck groups coverage of the same story from different outlets into one **stack**, so you see who is reporting what without scrolling past repeats.

<table>
<tr>
<td width="46%" valign="top">
<img src="docs/assets/stacks-preview.svg" alt="Illustration of the Stacks screen" width="100%">
<sub><i>Illustration of the Stacks tab. A masthead with your counts, filter chips, and stories drawn as a pile of cards with a dot for each outlet.</i></sub>
</td>
<td valign="top">

### Highlights

| | |
| --- | --- |
| 🗂️ **Stacks** | Same story, many outlets, one card. Dots show who covers it. |
| 🏘️ **Local** | Riverhead and North Fork headlines, sections and a community desk. |
| 📰 **Read at the source** | Headlines, source, date and link only. Stories open on the publisher's own page. |
| 🔊 **Listen** | Briefings and headlines read aloud. |
| 📝 **Meeting notes** | Capture hearings, set follow-up reminders, export to text or PDF. |
| 🧩 **Widget** | Latest headlines on the Home Screen. |
| 🎨 **Three looks** | Flagship, Ledger (print-inspired) and Signal. |
| ♿ **Accessible** | VoiceOver, Voice Control, Dynamic Type, Increase Contrast, Reduce Motion and more. |

</td>
</tr>
</table>

## How it treats publishers

SignalDeck is supported by ads, so it is built not to free-ride on the newsrooms it points to:

- **Headlines and links only.** No article text, excerpts or images are copied or stored.
- **No scraping.** Only the RSS and Atom feeds that publishers syndicate are read.
- **No rewrites.** Every story opens on the publisher's own page, ads and paywall intact.
- **Your controls.** A blocked-publisher list and a Freshness Delay that holds fresh headlines back.

The reasoning and the code that enforces it are in [`docs/CONTENT_POLICY.md`](docs/CONTENT_POLICY.md) and `SignalDeck/ContentPolicy.swift`.

## Accessibility

SignalDeck follows the iOS accessibility settings instead of just adding its own toggles: VoiceOver with custom actions, Voice Control, Dynamic Type through the largest sizes, Increase Contrast, Reduce Motion, Reduce Transparency, Differentiate Without Color and Bold Text. Status never relies on color alone, tap targets are at least 44 pt, and status colors are tested for contrast. Details and a test checklist: [`docs/ACCESSIBILITY.md`](docs/ACCESSIBILITY.md).

## Getting started

**Requirements:** Xcode 26 or later, iOS 26.2 or later.

```bash
git clone https://github.com/rike4545/SignalDeck.git
cd SignalDeck
open SignalDeck.xcodeproj
```

1. Let Swift Package Manager resolve Firebase and Google Mobile Ads.
2. Select your development team for the app, widget and test targets.
3. Run the `SignalDeck` scheme on a simulator or device.

Before shipping you also need the App Group, a `GoogleService-Info.plist` for your bundle ID, and the AdMob setup. The full list is in [`docs/RELEASE_CHECKLIST.md`](docs/RELEASE_CHECKLIST.md).

## Project layout

```
SignalDeck/
├── SignalDeck/              App target
│   ├── Stacks/              Story stacks: feeds, SwiftData models, Home, reader, briefing
│   ├── ContentPolicy.swift  Publisher-respect rules
│   ├── Accessibility.swift  System-accessibility bridge, announcements, status badges
│   ├── BrandTheme.swift     Three visual styles and shared tokens
│   └── *.lproj/             English and Spanish strings
├── SignalDeckWidget/        Home Screen widget
├── SignalDeckTests/         Unit tests (content policy, text sanitizer, accessibility plumbing)
├── SignalDeckUITests/       Accessibility-audit UI tests
├── docs/                    Policy, accessibility, ads, release, store copy, copy guide, ideas
├── scripts/                 copy-lint.py (flags model-written copy)
├── DESIGN.md                Visual language
└── AGENTS.md                Agent instructions (CLAUDE.md imports it)
```

## Docs

| Document | What's in it |
| --- | --- |
| [Content policy](docs/CONTENT_POLICY.md) | Why and how SignalDeck avoids free-riding on publishers |
| [Ads](docs/ADS.md) | AdMob placements, gating, and privacy and consent status |
| [DESIGN.md](DESIGN.md) | The visual language: looks, color, type, components, rules |
| [Copy](docs/COPY.md) | How SignalDeck writes, and the linter that checks it |
| [AGENTS.md](AGENTS.md) | Instructions for coding agents working on the repo |
| [Credits](docs/CREDITS.md) | Design and copy guidance adopted from two open-source repos |
| [Accessibility](docs/ACCESSIBILITY.md) | What is supported and how to test it |
| [Release checklist](docs/RELEASE_CHECKLIST.md) | Apple, Firebase and AdMob setup before shipping |
| [App Store copy](docs/APP_STORE_COPY.md) | Draft listing text with character counts |
| [Feature ideas](docs/FEATURE_IDEAS.md) | What could come next |

## Identifiers

Bundle ID `Me.SignalDeck` (widget `Me.SignalDeck.widget`), App Group `group.Me.SignalDeck.shared`, URL scheme `signaldeck://`. The app is free and supported by ads only; there are no subscriptions or in-app purchases.

## License

[MIT](LICENSE). Publications shown in the app belong to their respective publishers.
