#!/usr/bin/env python3
"""Flag copy that reads as model-written, in the text people actually see.

Rules are adapted from the "copy tells" in Leonxlnx/taste-skill (MIT):
https://github.com/Leonxlnx/taste-skill  (skills/taste-skill/references/copy-tells.md)
One tell proves little; clusters are the signal. Exit code 1 if any BAN-level finding exists.

Usage:  python3 scripts/copy-lint.py            # lint the default user-facing files
        python3 scripts/copy-lint.py FILE...    # lint specific files
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

BAN_WORDS = """delve tapestry realm embark beacon multifaceted paradigm myriad plethora meticulous intricate
interplay garner boasts elevate unlock unleash empower harness supercharge turbocharge seamless seamlessly
effortless effortlessly cutting-edge revolutionary transformative holistic next-level next-generation
world-class best-in-class game-changer game-changing state-of-the-art bespoke synergy leverage reimagine
powerful robust nestled unparalleled unrivalled""".split()

VIRTUE_WORDS = """honest calm quiet quietly actually genuinely truly simply thoughtful thoughtfully carefully
intentional steady dependable""".split()

STOCK_PHRASES = [
    "in today's fast-paced", "unlock the power", "the future of", "say goodbye to", "whether you're",
    "join thousands", "trusted by", "imagine a world", "ready to transform", "look no further",
    "one-stop shop", "made simple", "at your fingertips", "in just a few clicks", "it's not just",
    "not only", "here's the thing", "let that sink in", "certainly!", "i hope this helps",
]

DEAD_METAPHORS = ["ecosystem", "landscape", "journey", "in the heart of", "the world of", "where x meets y"]

RULES = [
    # (id, level, compiled regex, message)
    ("em-dash", "CAP", re.compile(r"—"), "em dash (cap: use a period, colon or comma)"),
    ("exclaim", "CAP", re.compile(r"[A-Za-z)]!(\s|$)"), "exclamation mark in body copy"),
    ("ing-rider", "CAP", re.compile(r",\s+(ensuring|allowing|enabling|helping|making|giving)\s", re.I), "-ing rider tacked onto a fact"),
    ("puffery", "CAP", re.compile(r"\b(serves as|stands as|plays a key role)\b", re.I), "puffery: use 'is' or 'has'"),
    ("two-fragment", "CAP", re.compile(r"^[A-Z][^.!?]{1,30}\.\s[A-Z][^.!?]{1,40}\.$"), "two-fragment heading 'X. Y.'"),
    ("negation-run", "CAP", re.compile(r"\bNo [a-z ]+, no [a-z ]+", re.I), "negation run: keep only refusals people can check"),
    ("proof-figure", "CAP", re.compile(r"\b\d{1,3}(,\d{3})*\+? (teams|users|people|readers)\b", re.I), "unsourced proof figure"),
]

for w in BAN_WORDS:
    RULES.append((f"ban:{w}", "BAN", re.compile(rf"\b{re.escape(w)}\b", re.I), f"banned word '{w}': name the fact it stands in for"))
for w in VIRTUE_WORDS:
    RULES.append((f"virtue:{w}", "BAN", re.compile(rf"\b{re.escape(w)}\b", re.I), f"virtue word '{w}': show it, don't claim it"))
for p in STOCK_PHRASES:
    RULES.append((f"stock:{p}", "BAN", re.compile(re.escape(p), re.I), f"stock line '{p}'"))
for p in DEAD_METAPHORS:
    RULES.append((f"metaphor:{p}", "CAP", re.compile(re.escape(p), re.I), f"dead metaphor '{p}': name the thing"))

# docs/COPY.md and docs/CREDITS.md are left out on purpose: they quote the patterns they describe.
DEFAULT_FILES = [
    "README.md",
    "DESIGN.md",
    "AGENTS.md",
    "docs/ADS.md",
    "docs/ACCESSIBILITY.md",
    "docs/APP_STORE_COPY.md",
    "docs/CONTENT_POLICY.md",
    "docs/FEATURE_IDEAS.md",
    "docs/RELEASE_CHECKLIST.md",
    "SignalDeck/en.lproj/Localizable.strings",
]
SWIFT_GLOBS = ["SignalDeck/**/*.swift"]

# String literals in Swift that people read: Text("..."), title/subtitle/body/description/message args.
SWIFT_LITERAL = re.compile(r'(?:Text|Label|subtitle:|title:|body:|description:|message:)\s*\(?\s*"((?:[^"\\]|\\.){12,})"')
STRINGS_VALUE = re.compile(r'^"(?:[^"\\]|\\.)*"\s*=\s*"((?:[^"\\]|\\.)*)";')
IGNORE_FILE_PARTS = ("SignalDeckTests", "SignalDeckUITests", "GoogleService")


def iter_copy(path: Path):
    """Yield (line_number, text) of human-readable copy in a file."""
    suffix = path.suffix
    in_code = False
    for n, line in enumerate(path.read_text(encoding="utf-8", errors="ignore").splitlines(), 1):
        if suffix == ".md":
            if line.strip().startswith("```"):
                in_code = not in_code
                continue
            if in_code or line.strip().startswith(("|", "<", "[![", "![", "#!")) or "http" in line and len(line) < 20:
                continue
            text = re.sub(r"`[^`]*`", "", line)          # inline code is not copy
            text = re.sub(r"\]\([^)]*\)", "]", text)     # link targets are not copy
            if text.strip():
                yield n, text
        elif suffix == ".strings":
            m = STRINGS_VALUE.match(line)
            if m:
                yield n, m.group(1)
        elif suffix == ".swift":
            for m in SWIFT_LITERAL.finditer(line):
                text = m.group(1)
                if " " in text and not text.startswith(("com.", "http", "app_", "sd_")):
                    yield n, text


# Literal names of real features. "Quiet Hours" is the iOS term for a notification schedule, not a virtue claim.
ALLOWED_TERMS = re.compile(r"quiet hours", re.I)


def lint(path: Path):
    findings = []
    for n, original in iter_copy(path):
        text = ALLOWED_TERMS.sub("", original)
        for rid, level, rx, msg in RULES:
            if rx.search(text):
                findings.append((level, path, n, rid, msg, original.strip()))
    return findings


def main(argv):
    files = [Path(a) for a in argv] if argv else [ROOT / f for f in DEFAULT_FILES]
    if not argv:
        for g in SWIFT_GLOBS:
            files += [p for p in ROOT.glob(g) if not any(part in str(p) for part in IGNORE_FILE_PARTS)]
    all_findings = []
    for f in files:
        if f.exists():
            all_findings += lint(f)

    bans = [f for f in all_findings if f[0] == "BAN"]
    for level, path, n, rid, msg, text in sorted(all_findings, key=lambda f: (f[0] != "BAN", str(f[1]), f[2])):
        rel = path.relative_to(ROOT) if path.is_absolute() and ROOT in path.parents else path
        snippet = text if len(text) <= 110 else text[:107] + "..."
        print(f"{level:3} {rel}:{n}  {msg}\n      {snippet}")
    caps = len(all_findings) - len(bans)
    print(f"\n{len(bans)} ban-level, {caps} cap-level finding(s) in {len([f for f in files if f.exists()])} file(s).")
    return 1 if bans else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
