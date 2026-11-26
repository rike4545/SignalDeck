# DESIGN.md

The visual language of SignalDeck, written so a person or an agent can make the next decision without asking.
Tokens, rules and the reason for each live in this one file. Code that implements them:
`SignalDeck/BrandTheme.swift`, `SignalDeck/Stacks/StacksComponents.swift`, `SignalDeck/Stacks/StacksStyle.swift`,
`SignalDeck/Accessibility.swift`. Companion files: [`AGENTS.md`](AGENTS.md) for coding agents,
[`docs/COPY.md`](docs/COPY.md) for words, [`docs/ACCESSIBILITY.md`](docs/ACCESSIBILITY.md) for testing.

## 1. Atmosphere

A news reader should feel like a good front page: headlines first, with little else competing for attention.
Surfaces are warm paper in light mode and near-black in dark mode. One accent color does the work of
ribbons, links, selection and the masthead. SignalDeck has three looks; the layout is identical in all
three and only the tokens change.

| Look | Mood | Accent | Shape |
| --- | --- | --- | --- |
| **Flagship** (default) | Bold newsroom red on warm paper | `#E12025` | Soft: 10 to 22 pt radii |
| **Ledger** | Print desk: ink, serif headlines, tight corners | `#111111` | Square: 8 to 10 pt radii |
| **Signal** | Live desk: teal accent, cool surfaces | `#0C7C72` | Round: 14 to 28 pt radii |

Why three: readers differ in what they find easy to read. Ledger and Signal are not themes for decoration.
They are real alternatives (serif versus sans, low versus high saturation), so a look must never change
information, only presentation.

## 2. Color

Every screen reads colors from `BrandTheme`. Never hard-code a hex value in a view, except the fixed outlet
palette in section 6. Values are `light / dark`.

### Flagship

| Role | Token | Value | Used for |
| --- | --- | --- | --- |
| Accent | `accent` | `#E12025` | Ribbons, selected chips, links, masthead surface |
| Accent, strong | `accentDark` | `#8C2629 / #FF6B6F` | Small caps labels, selected chip text |
| Accent, soft | `accentSoft` | `#F5B8AE / #5A2226` | Ribbon gradient midpoint, tints |
| Border | `border` | `#DCCFC8 / #31353B` | Card strokes, chip outlines |
| Screen | `surface` | `#F4EFE9 / #0D0F12` | Backdrop |
| Card | `cardSurface` | `#FFFDFC / #15181C` | Cards, rows |
| Chrome | `chromeSurface` | `#FBF5F0 / #101216` | Tab bar, navigation bar, reader header |
| Warm tint | `warmTint` | `#F3DED6 / #3D2124` | Gradient wash on backdrop and cards |
| Cool tint | `coolTint` | `#E6ECEF / #182028` | Gradient wash on backdrop and cards |

Ledger and Signal use the same roles; their values are in `BrandTheme.palette`.

### Rules

1. **White text only on the accent surface**, and only where contrast is 4.5:1 or better. Flagship's accent
   is 4.7:1, Ledger's 18.9:1, Signal's 5.1:1. The masthead darkens its top-left corner so the text stays
   above that line.
2. **Status text uses `A11yColor`**, not raw red, orange or green. Orange body text on white is about 2.2:1.
   `A11yColor.warning` `#9A4A00 / #FFB454`, `.danger` `#B3261E / #FF8A80`, `.success` `#1B6E3A / #7BE0A0`
   are 6:1 or better on light and 8:1 or better on dark.
3. **Color never carries meaning alone.** Read, saved, health and filter state are always shape plus a word
   plus color (`StatusBadge`, checkmarks on selected chips, outlines).
4. **Increase Contrast** swaps gradients for flat `cardSurface` and black strokes via
   `appSettings.effectiveHighContrast`.

## 3. Typography

System fonts only; Dynamic Type is never overridden except by the user's own in-app text size.

| Role | Flagship and Signal | Ledger | Token |
| --- | --- | --- | --- |
| Story title | `.headline` semibold | `.title3` serif semibold | `BrandTheme.headlineFont()` |
| Section or screen title | `.title3` bold / black | `.title2` serif bold | `BrandTheme.titleFont()` |
| Supporting text | `.subheadline` | `.body` serif | `BrandTheme.bodyFont()` |
| Masthead title | `.title` heavy / `.largeTitle` black | `.largeTitle` serif bold | `StacksHeroCard` |
| Labels and metadata | `.caption` / `.caption2`, semibold or bold | same | inline |
| Numbers (counts) | `.title2` rounded bold, monospaced digits | same | `HeroStat` |

Rules: time stamps and region chips are uppercase `caption2` bold. At accessibility text sizes, line limits
are lifted and side-by-side layouts stack (`AdaptiveStack`). Titles are never truncated there.

## 4. Layout and spacing

- Side insets are 16 pt on iPhone and 32 pt on iPad (`DeviceLayout.rowInsets`), equal on both sides.
- Content column is capped on iPad (`DeviceLayout.contentWidth` 1180, `readingWidth` 760).
- Cards: 16 pt inner padding, 8 to 10 pt between rows, 22 pt under a piled stack so its edges show.
- One section per idea. A screen is a masthead, a filter row, then cards. Do not add a second masthead.
- Tap targets are at least 44 x 44 pt (`minimumTapTarget()`); visuals may be smaller than the target.

## 5. Depth

Flat surfaces with a hairline stroke (`cardStroke`, 1 pt) and one soft shadow (`cardShadow`: radius 8, y 3,
opacity 0.05 to 0.11 by look). No materials or blur on content, so Reduce Transparency needs no special case.
Shadows disappear in high contrast and when Reduce Motion is on.

## 6. Components

| Component | File | Purpose and rules |
| --- | --- | --- |
| `StacksHeroCard` | `Stacks/StacksComponents.swift` | Masthead: date, daypart, "Your stacks", three counts, refresh. White on accent (Flagship, Signal), plain on paper (Ledger), black in high contrast |
| `StackCard` | `Stacks/HomeView.swift` | One story: ribbon, time, title, outlet dots, region. One VoiceOver element with custom actions |
| `StackLayersBackground` | `Stacks/StacksComponents.swift` | One or two card edges under a story that has several items. Decorative |
| `SourceDots` | `Stacks/StacksComponents.swift` | Overlapping outlet initials. Eight fixed swatches, white initials at 5.7:1 or better; a repeat inside one stack moves to the next free swatch |
| `StatusBadge` | `Accessibility.swift` | Icon + word + tint |
| `StacksEmptyState` | `Stacks/StacksComponents.swift` | Icon badge, title, one sentence, then the actions |
| `stacksCard()` | `Stacks/StacksStyle.swift` | Card surface: gradient fill, stroke, shadow |
| `stacksScreenBackground` / `stacksFormBackground` | `Stacks/StacksStyle.swift` | The shared backdrop for lists and forms |
| Ad card | `AdBannerView.swift` | Labeled "Ad" or "Sponsored", between content, never pinned |

## 7. Motion

Short and functional: a 0.25 s snap for expand and collapse, a numeric roll on counts, a light selection
haptic on filters and stacks. Nothing loops or autoplays. With Reduce Motion (system or in-app) every
animation is replaced by an instant change.

## 8. Do and don't

**Do**
- Start from an existing component; add a token before adding a one-off value.
- Show the outlet, the time and the region on every story, so readers can judge it before opening.
- Write the empty, error and loading states first. They are what a new reader sees.
- Check every change in all three looks, at the largest text size, with Increase Contrast on and in dark mode.

**Don't**
- Don't store or display publisher excerpts or images (see `docs/CONTENT_POLICY.md`). Cards are headline-level by design.
- Don't caption decorative graphics, and don't present an illustration as a screenshot. `docs/assets/stacks-preview.svg` is labeled an illustration for that reason.
- Don't pin ads to a screen edge, put them over controls, or show them in the first 30 seconds.
- Don't add a fourth text size, a second accent color or a new corner radius without adding it to `BrandTheme`.
- Don't use emoji as bullets or icons in the app. SF Symbols only.

## 9. Responsive and platform

- iPhone: single column. iPad: capped content width, 32 pt insets, same components.
- Dark mode is first-class: every color token has a dark value.
- Spanish strings exist for all UI text; layouts must survive 30 percent longer strings.

## 10. Prompting an agent for a new screen

Give the agent this file plus the task. A good brief names the screen, its data, and which existing components
to reuse. For example:

> Build an "Outlet detail" screen. It lists the stacks one outlet appears in. Use `StacksEmptyState` for
> no stories, `stacksCard()` rows with `SourceDots`, `stacksScreenBackground` for the list, and
> `BrandTheme.headlineFont()` for titles. Follow DESIGN.md sections 2 to 8, add VoiceOver labels and custom
> actions as in `StackCard`, and write copy that passes `python3 scripts/copy-lint.py`.

Ask the agent to report which of the three looks, text sizes and accessibility settings it checked. If it
cannot run the app, it should say so instead of describing the result.

## Credits

Format after the `DESIGN.md` convention described in
[VoltAgent/awesome-claude-design](https://github.com/VoltAgent/awesome-claude-design) (MIT): token, rule and
rationale in one plain-text file. Principles on restraint, one system and plain copy are drawn from
[Leonxlnx/taste-skill](https://github.com/Leonxlnx/taste-skill) (MIT). See [`docs/CREDITS.md`](docs/CREDITS.md)
for what was and was not adopted.
