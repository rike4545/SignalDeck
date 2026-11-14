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

## Privacy and consent status

| Item | Status |
| --- | --- |
| Privacy manifest (`PrivacyInfo.xcprivacy`) for the app and the widget | Added. Declares UserDefaults use and `NSPrivacyTracking = false` |
| Google Mobile Ads and Firebase SDK manifests | Shipped by the SDKs |
| App Tracking Transparency prompt (`NSUserTrackingUsageDescription`) | **Not implemented.** Without it the app cannot use the advertising ID, so ads are less personalized |
| Google User Messaging Platform (UMP) consent form | **Not implemented.** Google requires a certified consent flow to serve ads to users in the EEA, UK and Switzerland |
| App Store Connect "App Privacy" answers | Yours to complete. Declare the data AdMob collects and whether you track |

### Decisions still open

1. **UMP (recommended before any release outside the US).** Add the `GoogleUserMessagingPlatform` package,
   create a consent message in AdMob (Privacy & messaging), and call the consent flow before
   `MobileAds.shared.start`. Without it, ad serving to EEA/UK users can be limited.
2. **ATT (optional).** Adds the system "Allow tracking?" prompt. If you add it, set `NSPrivacyTracking` to
   `true` in both privacy manifests, list Google's tracking domains, add the usage description to
   `Info.plist`, and answer the App Store tracking questions accordingly.

## Policy checklist

- [x] Ads labeled and visually separated from content
- [x] No ads over or directly under tappable controls
- [x] No ads in the first 30 seconds of a session
- [x] No ad-click prompts or incentives
- [x] Test ads in debug builds only
- [ ] Consent flow for EEA/UK users (UMP)
- [ ] App Privacy labels completed in App Store Connect
