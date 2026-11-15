# Ads (AdMob)

SignalDeck is free and supported by Google AdMob. This page records where ads appear, how they are gated,
and what is and is not configured for privacy and consent.

## Identifiers

| Item | Value |
| --- | --- |
| AdMob app ID (`Info.plist`, `GADApplicationIdentifier`) | `ca-app-pub-9917450718827221~7971521877` |
| Banner unit "LocalAD134" | `ca-app-pub-9917450718827221/8466345898` |
| Native unit "Road123" | `ca-app-pub-9917450718827221/8387677009` |
| Debug builds | Google's test banner and native units (see `AdMobConfig`) |

The SDK starts once at launch (`MobileAds.shared.start`). `SKAdNetworkItems` is present in `Info.plist`.

## Where ads appear

All placements are labeled ("Ad" or "Sponsored"), sit **between** content rows, and are never pinned to a
screen edge or placed over controls.

| Screen | Placement |
| --- | --- |
| Local (headlines) | Native card (Road123) below the filter summary, plus a banner card (LocalAD134) after every few headlines |
| Sections | Banner card between the summary header and the section list |
| Community | Banner card inside the list, below the intro card |
| **Stacks** | Banner card after the 3rd stack, then after every 10th |
| **Stack coverage** | One banner card after the list of stories |

Every placement checks `appExperience.canShowAds`, which turns on 30 seconds after launch, so the first
moments of each session are ad-free. There are no subscriptions, so nothing else turns ads off.

## Privacy and consent

| Item | Status |
| --- | --- |
| Google UMP consent flow (`ConsentManager.swift`) | **Implemented.** The Mobile Ads SDK starts only after consent allows ad requests |
| "Ad Privacy Choices" entry in Settings | Shown automatically wherever Google requires it |
| Privacy manifest (`PrivacyInfo.xcprivacy`) for the app and the widget | Added. UserDefaults use declared, `NSPrivacyTracking = false` |
| Google Mobile Ads and Firebase SDK manifests | Shipped by the SDKs |
| App Tracking Transparency prompt | Not implemented (optional, see below) |
| AdMob consent messages | **You must create and publish them** (steps below). Until you do, no form is shown |
| App Store Connect "App Privacy" answers | Yours to complete |

### How the consent flow works

1. At launch `ConsentManager` asks Google whether this user needs a consent form, and shows it if so.
2. Ads are held back until `canRequestAds` is true. Every placement already checks
   `AppExperienceStore.canShowAds`, which now includes consent.
3. People who already answered (or are in a region with no requirement) get ads immediately; the check still
   runs in the background on every launch.
4. In regions where a choice must stay changeable, Settings shows **Ad Privacy Choices**.

### AdMob console setup (required)

The form's wording and choices come from messages you publish in AdMob, not from the app.

1. AdMob > **Privacy & messaging**.
2. **European regulations**: create a message for the app, using Google's consent options. Publish it.
3. **US states regulations**: create a message if you want the US state privacy notice and opt-out. Publish it.
4. Add your privacy policy URL where the message asks for one.
5. Under the app's settings, make sure the app's App Store listing is linked.

### Testing the form

- Debug build, simulator or a test device, with the launch argument **`-UMPForceEEA`** (Xcode: Product >
  Scheme > Edit Scheme > Run > Arguments). The EEA consent form should appear on first launch, and ads
  should not load until you answer.
- To see it again, delete the app or call `ConsentInformation.shared.reset()` in a debug build.
- With no published message the SDK reports that no form is required and ads start immediately.

### Still optional: App Tracking Transparency

Adds the system "Allow tracking?" prompt so Google can use the advertising ID. If you add it, set
`NSPrivacyTracking` to `true` in both privacy manifests, list Google's tracking domains, add
`NSUserTrackingUsageDescription` to `Info.plist`, and answer the App Store tracking questions accordingly.

## Policy checklist

- [x] Ads labeled and visually separated from content
- [x] No ads over or directly under tappable controls
- [x] No ads in the first 30 seconds of a session
- [x] No ad-click prompts or incentives
- [x] Test ads in debug builds only
- [x] Consent flow for EEA/UK users (UMP) in the app
- [ ] Consent messages created and published in AdMob
- [ ] App Privacy labels completed in App Store Connect
