# Accessibility

## What changed in the merge

**Follows iOS system settings** (previously only in-app toggles existed) via `SystemAccessibilityBridge`:
Increase Contrast, Reduce Motion, Differentiate Without Color, Reduce Transparency, Bold Text. Views read
`appSettings.effectiveHighContrast` / `effectiveReduceMotion` / `needsNonColorCues`.

**VoiceOver**
- Story stacks are one element with title, source, time, read/saved state, source count, and an
  expanded/collapsed value; "Why am I seeing this?", Save, and Mark all read are custom actions (they were
  swipe/long-press only).
- Filter chips announce selected state; stat pills read as "Unread: 12"; decorative icons are hidden.
- Toasts are announced, read with their kind (Success/Error...), and tap to dismiss.
- Save/read changes announce their result.
- Headings are marked, unlabeled icon buttons now have labels, tab changes from links are announced.

**Dynamic Type / large text**
- Rows switch from side-by-side to stacked at accessibility sizes (`AdaptiveStack`), line limits are lifted,
  stat pills reflow in an adaptive grid, and the reader zooms the publisher page with text size.

**Color and contrast**
- Orange body text (about 2.2:1) replaced by `A11yColor` (6.3:1+ light, 8:1+ dark; checked in tests).
- Health, read, saved and filter states use icon + word + border, not color alone.
- Cards use solid surfaces with Reduce Transparency / Increase Contrast.

**Motor / hearing / cognitive**
- 44 pt minimum targets on chips and rows; toasts last 4-8 s instead of 2 s.
- **Listen**: reads a briefing or headline aloud (system voice).
- Motion-free transitions with Reduce Motion.

## Testing checklist

Run each on iPhone and iPad:

1. VoiceOver: swipe through Stacks, open the actions rotor on a stack, refresh, toggle a filter.
2. Voice Control: "Show names", then "Tap Filters", "Tap Refresh".
3. Switch Control / Full Keyboard Access: reach every control; custom actions appear in the menu.
4. Settings > Display & Text Size > Larger Text > AX5 (and the in-app Accessibility size).
5. Bold Text, Increase Contrast, Reduce Transparency, Differentiate Without Color, Smart Invert.
6. Reduce Motion on: no sliding toasts or animated banners.
7. Xcode Accessibility Inspector audit, plus `SignalDeckUITests.testAccessibilityAuditOnEveryTab`.

## Known gaps

- The publisher's web page (WKWebView) is only as accessible as the publisher made it.
- The widget has not yet been audited for Dynamic Type and VoiceOver ordering.
- Spanish strings for new UI were machine-assisted and should be reviewed by a native speaker.
