# Copy

How SignalDeck writes: in the app, in the README and docs, and on the App Store. Run
`python3 scripts/copy-lint.py` before committing text; it flags the patterns below.

## Voice

Plain and specific. Say what the thing does, to whom, with the numbers the product really has. A news app
should sound like a good headline: a subject, a verb, a fact.

- Sentence case everywhere. Buttons start with a verb: "Add source", "Mark all read".
- Errors say what happened and what to do next: "Couldn't load the page. Try again or open it in Safari."
- Empty states say why it is empty and offer the next step.
- Name features by what they do. A feature that is literally called "Quiet Hours" keeps its name.
- Facts about the product (what is and is not stored, where ads appear) are stated once, flatly, in the places
  people look for them, and worded the same wherever they repeat.

## Words that read as model-written

Adapted from the "copy tells" in [Leonxlnx/taste-skill](https://github.com/Leonxlnx/taste-skill) (MIT). One
tell proves little; clusters and repetition are the signal.

| Pattern | Examples | Instead |
| --- | --- | --- |
| Hype words (ban) | seamless, powerful, robust, effortless, unlock, elevate, game-changing, cutting-edge | Name the fact: the steps, the failure case, the number |
| Stock lines (ban) | "unlock the power of", "at your fingertips", "it's not just X, it's Y", "join thousands" | Say the thing itself |
| Virtue words (ban, about ourselves) | honest, calm, quiet, genuinely, simply, thoughtful, intentional | Show it with a fact or an admission |
| Em dashes (cap) | "news — grouped" | Period, colon or comma |
| Exclamation marks (cap) | "Welcome!" | A plain sentence |
| `-ing` riders (cap) | ", ensuring a smooth start" | Cut it, or state the fact |
| Two-fragment headings (cap) | "Twelve sources. Three ways to read." | A plain sentence or a name with a claim |
| Negation runs (cap) | "No forms, no back-and-forth" | Keep one only if each item is a refusal the reader can check |
| Proof figures | "10,000+ readers", "3x faster" | Only figures we can source, in a sentence |
| Invented specifics | made-up times, batch numbers, testimonials | Real details only, or a plainer line |
| Dead metaphors | ecosystem, landscape, journey | Name the street or the thing |

Rules of thumb: end on information, not a flourish. Don't write about the page ("Below you'll find"). Spend
words where there is something to say; a section may be two lines.

### Watch for over-correction

Banning a habit breeds its nearest substitute. After removing hype words, check for calm-sounding
replacements (quietly, steady, simply). After removing em dashes, check for comma splices. After "avoid threes",
check that lists aren't all pairs. List as many items as there are.

## Where copy lives

| Place | Source |
| --- | --- |
| In-app strings | `SignalDeck/en.lproj/Localizable.strings`, `SignalDeck/es.lproj/Localizable.strings`, and literals in SwiftUI views |
| App Store listing | `docs/APP_STORE_COPY.md` (character counts in the headings) |
| README and docs | `README.md`, `docs/` |

New or changed strings need both languages. Spanish is written, not translated word for word, and should be
reviewed by a native speaker before release.

## Checklist

- [ ] Could a different news app have this exact sentence? If so, make it specific to SignalDeck.
- [ ] Every claim is true of the code today (ads, storage, consent, accessibility).
- [ ] No hype, virtue or stock phrases; `scripts/copy-lint.py` passes.
- [ ] Empty, error and loading text written, not left as defaults.
- [ ] Spanish string added; length checked in the layout.
