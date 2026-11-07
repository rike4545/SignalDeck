# SignalDeck

**SignalDeck** is a focused regional news reader for iPhone. It brings RSS and Atom sources into intelligent story stacks, so the important updates are easier to find and follow.

## What you can do

- **Regional story stacks** — follow local, regional, and national reporting in one feed.
- **Source discovery and management** — add RSS, Atom, and supported web sources.
- **A reader built for focus** — save stories, track read status, and manage JavaScript behavior by article or publisher.
- **SignalDeck Listen** — turn an article or an imported document into spoken audio with Apple's on-device text-to-speech voices. Adjust voice and speed, pause/resume, and follow word-level playback highlighting.
- **Document listening** — import PDF, TXT, Markdown, RTF, and HTML files from Files.
- **Stay current** — background refresh, notifications, and saved story states.
- **Native advertising** — clearly attributed AdMob native ads in the Home story feed, with Google test inventory in Debug builds.

## iOS 27 and iPhone Duo

SignalDeck is designed to resize across iPhone Duo's outer and inner displays and its folded, unfolded, and rotated poses. The app uses SwiftUI's standard `TabView`, `NavigationSplitView`, `NavigationStack`, system toolbars, and safe-area-aware scrolling so navigation adapts to the system's vertical control placement. Home uses a balanced split view: the feed stays in the primary column and story navigation opens in the detail column on wider layouts, collapsing naturally on compact layouts. Listen content is width-constrained for comfortable reading on the larger inner display.

The project retains iPhone landscape support and the SwiftUI `WindowGroup` scene lifecycle. Avoid `UIScreen.main`, fixed screen-size assumptions, and orientation/idiom checks for layout decisions. Build with Xcode 27.1 or later (iOS 27.1 SDK) to receive the full iPhone Duo layout behavior. Keep the iOS deployment target independent from the SDK version; verify compact, expanded, landscape, and partially folded poses in Device Hub.

## AdMob

SignalDeck uses the Google Mobile Ads SDK through Swift Package Manager and the User Messaging Platform (UMP) SDK for consent management. A native advanced ad is placed inline after the third story card on Home and is clearly labeled as an advertisement. Debug builds do not request ads by default. Developers can explicitly opt into Google's official native test ad unit by adding `-SignalDeckUseTestAds` to the Xcode scheme's Run arguments. Release builds always use the SignalDeck production native ad unit; the Google test unit is not selected in Release code.

Consent information is refreshed at every launch. Ad requests are gated by UMP's `canRequestAds` status, required consent forms are presented when needed, and Settings exposes the privacy-options form when UMP requires it. Configure the applicable privacy messages in AdMob under Privacy & messaging before release. Never use production ad inventory for development or click your own ads. Review Google's [AdMob policies](https://support.google.com/admob/answer/6128543) and [native ad implementation guidance](https://developers.google.com/admob/ios/native/advanced) before publishing.

## SignalDeck Listen

Open any story and tap the waveform button to listen. The **Listen** tab also accepts PDF, TXT, Markdown, RTF, and HTML documents from Files. DOCX, EPUB, and ODT imports are not currently supported. Speech is generated on the device using Apple's speech engine; SignalDeck does not upload document text to a third-party speech provider.

Article extraction depends on what the publisher makes available. Some paywalled or script-heavy pages may only provide the feed summary. Scanned/image-only PDFs do not contain selectable text and need OCR before they can be read aloud.

## Requirements

- Xcode 26 or later
- iOS 26.1 or later

Open `SignalDeck.xcodeproj` in Xcode, select a development team, and run the `SignalDeck` scheme.

## Brand

SignalDeck uses a high-contrast editorial identity: warm signal-orange accents, clean system typography, and waveform/signal imagery. The Listen experience follows the same visual language instead of introducing a separate product identity.

## License

SignalDeck is available under the [MIT License](LICENSE).
