# CONTEXT

Short working state for the next session (person or AI). Read this first, then `README.md`.
Keep it under ~40 lines. Update it at the end of every working session. This repo is public: keep this file technical — no credentials, business plans or private notes.

## Current focus
- SwiftUI RSS/Atom news reader with regional story stacks.

## Decisions locked
- Native ads are back alongside the 320x50 banner (owner decision, December 30, 2026). They load right after consent, a card shows only once its ad is ready, and an unused ad is replaced after 55 minutes (`NativeAds.swift`).
- No in-app purchases (owner decision, December 31, 2026). Remove Ads was taken out after App Review rejected 2026.12.26 (43) under Guideline 2.1(b).
- Fixed 320x50 banner (PR #15).
- Never described as free (PR #13).
- App asks for tracking permission (PR #11).

## Verify (run before calling anything done)
```bash
# Build (no signing)
xcodebuild -project "SignalDeck.xcodeproj" -scheme "SignalDeck" \
  -sdk iphonesimulator -destination "generic/platform=iOS Simulator" \
  CODE_SIGNING_ALLOWED=NO build
# Unit tests — pick a simulator id from: xcrun simctl list devices available | grep iPhone
xcodebuild -project "SignalDeck.xcodeproj" -scheme "SignalDeck" \
  -destination "platform=iOS Simulator,id=<UDID>" \
  CODE_SIGNING_ALLOWED=NO -only-testing:"SignalDeckTests" test
```
Expected: `** BUILD SUCCEEDED **` and `** TEST SUCCEEDED **`. UI tests are not part of this check — say so rather than implying they passed. Simulator ads are Google test ads; production serving needs a release-like device build checked with Ad Inspector.

## Open questions / deferred
- Open PR #1 merges the former RiverheadLocal app in (pairs with RiverheadLocal PR #2).
- Open PR #2 (Listen + native ads + iPhone Duo): native ads conflict with banner-only.

## Pick up here
Decide the RiverheadLocal merge, then rework PR #2 without native ads.

_Last updated: 2026-12-06_
