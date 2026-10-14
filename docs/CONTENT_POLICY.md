# Content policy: don't free-ride on publishers

SignalDeck shows ads and sells an ad-free subscription, so it is a commercial news product. The design
follows the logic of two news-aggregation disputes:

- ***Associated Press v. Meltwater U.S. Holdings*** (S.D.N.Y. 2013). Meltwater scraped news sites and sold
  clients excerpts of the stories (headline plus the opening text). The court found this infringed the AP's
  copyright, rejected fair use, and treated the service as free-riding on costly newsgathering.
- ***Associated Press v. All Headline News*** (2009). The AP sued AHN for rewriting and distributing AP
  stories without credit or a license, relying on "hot news" misappropriation; the case settled.

The common thread is not that linking to news is unlawful. It is that a paid service may not take the
substance of a publisher's work (text, excerpts, rewrites) and hand it to its own customers in place of the
publisher. SignalDeck therefore does the opposite: it is a pointer that sends readers to the publisher.

## Rules (enforced in code by `ContentPolicy`)

| Rule | Where it is enforced |
| --- | --- |
| Headline, source, date, link only. **No excerpts or ledes.** | `RSSAtomParsers`, `StacksStore` ingest, UI never renders `summary` |
| **No images** copied from publishers | Parsers drop `imageURL` |
| **No scraping.** Only RSS/Atom feeds the publisher syndicates | `FeedIngestor` rejects `.html` sources; type picker offers RSS/Atom only; the HTML scraper was deleted |
| **No rewriting or substitute summaries** | No AI/summary generation of publisher stories |
| Open the **publisher's own page** with its ads/paywall intact | `ReaderView` loads the original URL; scripts default **on** |
| **Attribution** on every story | Source name on cards, reader header, and briefings |
| Honor **publisher block-list** everywhere | `ContentPolicy.isBlocked` in ingest and in Add Source |
| **Freshness Delay** (hot-news courtesy) applies to Stacks too | `HomeView.computeStacks` |
| Only publishers already read by the original app are bundled | `PresetSourceSeeder` |

Third-party national publishers (BBC, CNN, Guardian, AP, Drudge, etc.) were removed from the bundled
list. Their feed terms often limit use to personal, non-commercial reading. Users may still add feeds
themselves, but the app will only ever show headlines and links for them.

## Before shipping

This is engineering guidance, not legal advice. Have counsel review it, especially:

- the terms of use for each bundled feed, since commercial use of a feed is a licensing question;
- breaking-news push notifications (headline + link only, same as the existing Riverhead behavior);
- a takedown/contact process (the About screen invites publishers to contact you).

`SignalDeckTests/ContentPolicyTests.swift` fails if excerpts, images, or scraping are switched back on.
