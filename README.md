# SignalDeck

**SignalDeck** is a focused regional news reader for iPhone. It brings RSS and Atom sources into intelligent story stacks, so the important updates are easier to find and follow.

## What you can do

- **Regional story stacks** — follow local, regional, and national reporting in one feed.
- **Source discovery and management** — add RSS, Atom, and supported web sources.
- **A reader built for focus** — save stories, track read status, and manage JavaScript behavior by article or publisher.
- **SignalDeck Listen** — turn an article or an imported document into spoken audio with Apple's on-device text-to-speech voices. Adjust voice and speed, pause/resume, and follow word-level playback highlighting.
- **Document listening** — import PDF, TXT, Markdown, RTF, HTML, and DOCX files from Files.
- **Stay current** — background refresh, notifications, and saved story states.

## SignalDeck Listen

Open any story and tap the waveform button to listen. The **Listen** tab also accepts documents from Files. Speech is generated on the device using Apple's speech engine; SignalDeck does not upload document text to a third-party speech provider.

Article extraction depends on what the publisher makes available. Some paywalled or script-heavy pages may only provide the feed summary. Scanned/image-only PDFs do not contain selectable text and need OCR before they can be read aloud.

## Requirements

- Xcode 26 or later
- iOS 26.1 or later

Open `SignalDeck.xcodeproj` in Xcode, select a development team, and run the `SignalDeck` scheme.

## Brand

SignalDeck uses a high-contrast editorial identity: warm signal-orange accents, clean system typography, and waveform/signal imagery. The Listen experience follows the same visual language instead of introducing a separate product identity.

## License

SignalDeck is available under the [MIT License](LICENSE).
