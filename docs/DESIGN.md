# Design language

SignalDeck has three looks (Flagship, Ledger, Signal) defined in `SignalDeck/BrandTheme.swift`. Every
screen, including the Stacks area, draws from those tokens, so switching looks restyles the whole app and
Increase Contrast, Reduce Motion and Reduce Transparency are honored everywhere.

## Principles

1. **Headlines are the content.** Large, high-contrast titles; metadata stays small and quiet.
2. **Show who, not just what.** Each outlet gets a dot, so a story covered three ways reads at a glance.
3. **Cards, not chrome.** Soft gradient surfaces, one hairline stroke, a gentle shadow; no heavy borders.
4. **Never color alone.** State is always shape + word + color (badges, check marks, borders).
5. **Calm motion.** Short springs, haptics on selection, and nothing moves when Reduce Motion is on.

## Tokens

| Token | Where | Notes |
| --- | --- | --- |
| `BrandTheme.accent` / `accentDark` | Ribbons, links, selected chips | Flagship red, Ledger ink, Signal teal |
| `BrandTheme.cardFill` / `cardStroke` | `stacksCard()` | Opaque, so no special case for Reduce Transparency |
| `BrandTheme.screenGradient` | `stacksScreenBackground`, `stacksFormBackground` | Same backdrop on every screen |
| `BrandTheme.headlineFont()` / `titleFont()` | Story titles, empty states | Serif in Ledger |
| `A11yColor` | Warnings, errors, success text | 6:1 or better on light, 8:1 or better on dark |
| `SourceDots.palette` | Outlet dots | Eight swatches, white initials at 5.7:1 or better |

## Components (`SignalDeck/Stacks/StacksComponents.swift`)

- **`StacksHeroCard`**: masthead with date and daypart, "Your stacks", live counts and the refresh action.
  White on the accent (4.7:1 or better) in Flagship and Signal, plain text on paper in Ledger, black in high contrast.
- **`SourceDots`**: overlapping initials per outlet. Colors are stable per name and never repeat within one
  stack. Decorative; the card's VoiceOver label names the sources.
- **`StackLayersBackground`**: one or two card edges under a story that has several items.
- **`StacksEmptyState`**: icon badge, title and message for first-run and empty screens.
- **`StatusBadge`** (`Accessibility.swift`): icon + word + tint for read, saved and source health.

## Adding a screen

1. Use `.stacksScreenBackground(highContrast:)` for lists and `.stacksFormBackground()` for forms and sheets.
2. Wrap cards in `.stacksCard()`; hide row separators and set `listRowBackground(Color.clear)`.
3. Titles in `BrandTheme.headlineFont()`; keep tap targets at least 44 pt.
4. Check it in all three looks, at the largest text size, and with Increase Contrast on.
