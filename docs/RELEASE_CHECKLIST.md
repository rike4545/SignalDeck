# Release checklist: shipping as the SignalDeck app

The project now uses the original SignalDeck identity (`Me.SignalDeck`). The code cannot do the console
steps below; until they are done, parts of the app will not work.

## 1. Apple Developer portal
- [ ] Confirm App ID `Me.SignalDeck` exists. Add **App Groups** (no In-App Purchase capability needed).
- [ ] Create App Group `group.Me.SignalDeck.shared` and enable it on **both** App IDs:
      `Me.SignalDeck` and `Me.SignalDeck.widget` (create the widget App ID if missing).
- [ ] Let Xcode regenerate provisioning profiles (automatic signing, team `RT25WXR9M5`).

## 2. App Store Connect (record 6756245743)
- [ ] No subscriptions or in-app purchases are used. If the record still has subscriptions from earlier plans, leave them unsubmitted
      or remove them, and answer "No" to in-app purchases in the app information.
- [ ] Version `2026.10.14`, build `24` (app and widget). Raise both if you have already uploaded higher numbers.
- [ ] Update description, keywords, screenshots, and the **App Privacy** answers (ads/AdMob, on-device notes,
      user-added feeds, Firebase AI for meeting-note polish; no purchases).
- [ ] Add a support/contact URL; the About screen invites publishers to contact you for feed removal.
- [ ] Existing SignalDeck users upgrade in place. Their stored headline excerpts/images are purged at launch.

## 3. Firebase  (**required, not done in code**)
`SignalDeck/GoogleService-Info.plist` still belongs to the old iOS app `Me.RiverheadLocal`
(project `riverheadlocal-f55a9`). Firebase AI, which powers Meeting Note polish, will not work correctly with
a mismatched bundle ID.
- [ ] In the Firebase console, add an iOS app with bundle ID `Me.SignalDeck`.
- [ ] Download its `GoogleService-Info.plist` and replace the file above.
- [ ] Enable the Firebase AI / Gemini API for that project and review App Check settings.

## 4. AdMob
The code uses the AdMob app `ca-app-pub-9917450718827221~7971521877`, banner `LocalAD134`
(`.../8466345898`) and native `Road123` (`.../8387677009`). That AdMob app was created for RiverheadLocal.
- [ ] In AdMob, link that app to the **SignalDeck** App Store listing (Apps > app settings), or create a new
      AdMob app for `Me.SignalDeck` and update `AdMobConfig` and `Info.plist` (`GADApplicationIdentifier`).
- [ ] The old SignalDeck AdMob app (`~9192745419`, banner `/9356396946`) is no longer used in code.
- [ ] Create and publish the consent messages in AdMob (Privacy & messaging: European regulations, and US
      states if wanted). The app already runs Google's consent flow; without a published message no form appears.
- [ ] Test the form once with the `-UMPForceEEA` launch argument. See [ADS.md](ADS.md).
- [ ] Decide on the optional ATT prompt (ADS.md).

## 5. Before upload
- [ ] Build and run unit tests and UI tests in Xcode 26 (this repo was edited without a compiler).
- [ ] Run the accessibility checklist in `docs/ACCESSIBILITY.md`.
- [ ] Have counsel review `docs/CONTENT_POLICY.md` and the terms of each bundled feed.
