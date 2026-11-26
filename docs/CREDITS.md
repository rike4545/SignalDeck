# Credits

SignalDeck's design and copy guidance draws on two public repositories, both MIT licensed. Nothing from
either repository is vendored into this one.

## VoltAgent/awesome-claude-design

https://github.com/VoltAgent/awesome-claude-design

A curated index of `DESIGN.md` files for well-known products, with a short explanation of the `DESIGN.md`
convention: one plain-text file holding token, rule and rationale so a design agent can stay on-system.

| Adopted | Not adopted |
| --- | --- |
| The `DESIGN.md` convention. SignalDeck's [`DESIGN.md`](../DESIGN.md) follows it | The linked brand files (Vercel, Linear, Notion and others). They describe other companies' identities, are hosted elsewhere, and target web products |
| The split between `AGENTS.md` for coding agents and `DESIGN.md` for design agents. See [`AGENTS.md`](../AGENTS.md) | Claude Design's upload flow. It needs the web workspace and builds web UI kits |

## Leonxlnx/taste-skill

https://github.com/Leonxlnx/taste-skill

An agent skill that builds company websites in a browser-verified workflow, with a large reference library
and a catalog of the tells that make copy read as model-written.

| Adopted | Not adopted |
| --- | --- |
| The copy tells, as [`docs/COPY.md`](COPY.md) and a small linter, `scripts/copy-lint.py` | The skill itself. It generates HTML landing pages, needs Node and Chrome, and registers a Stop hook that runs a script after every turn |
| Principles: one design system, equal edges, restraint with motion, real content over placeholders, no captions on decorative graphics | The component library (`fx-*`), shader effects, scroll scenes and photo workflow. They are web-only and out of keeping with a native news reader |
| The idea of a finish gate: check the output against written rules before calling it done. Here that is the checklist in `AGENTS.md` and `copy-lint.py` | Its sponsor material and marketing site structure |

The linter's word lists are a short adaptation of that repository's `copy-tells.md`; extend them in
`scripts/copy-lint.py` as new tells appear.
