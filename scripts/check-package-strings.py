#!/usr/bin/env python3
"""Fails when a localized string literal in Packages/*/Sources is missing from the app's catalog.

The packages ship no string catalog of their own: their strings resolve against the app bundle,
so Resources/Localizable.xcstrings must carry every key. Xcode only extracts strings from the
app targets' sources, so package keys are added by hand and marked "extractionState": "manual";
without that mark Xcode treats them as stale and drops them on the next sync.

Checked forms: String(localized: "…") and the SwiftUI views that take a literal
LocalizedStringKey as their first argument (Text, Button, Label, Toggle, Section, Menu).
Interpolations (\\(x)) become format placeholders, so "\\(n) matches" matches a catalog key
such as "%lld matches"; any placeholder type is accepted, since the type depends on the
interpolated value's type, which a text scan can't know.

Usage, from the repo root:  python3 -I scripts/check-package-strings.py
"""

import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
CATALOG = ROOT / "Resources" / "Localizable.xcstrings"
OPENERS = re.compile(r"\b(?:String\(\s*localized:|(?:Text|Button|Label|Toggle|Section|Menu)\()\s*")
PLACEHOLDER = r"%(?:\d+\$)?(?:@|l{0,2}[diuxX]|l?f|e|g)"
ESCAPES = {"n": "\n", "t": "\t", "r": "\r", "0": "\0", '"': '"', "'": "'", "\\": "\\"}


class Interpolation:
    """Marks where a \\( … ) interpolation sat in a parsed literal."""


def skip_interpolation(text, i):
    """Returns the index just past the ) closing an interpolation whose ( is at i - 1."""
    depth = 1
    while i < len(text) and depth:
        c = text[i]
        if c == '"':
            # A string inside the interpolation: skip it so its parens don't count.
            i += 1
            while i < len(text) and text[i] != '"':
                i += 2 if text[i] == "\\" else 1
        elif c == "(":
            depth += 1
        elif c == ")":
            depth -= 1
        i += 1
    return i


def unescape(raw, multiline):
    """Turns a literal's source body into parts: str runs and Interpolation markers."""
    parts, buf, i = [], [], 0
    while i < len(raw):
        c = raw[i]
        if c != "\\":
            buf.append(c)
            i += 1
            continue
        nxt = raw[i + 1]
        if nxt == "(":
            parts.append("".join(buf))
            buf = []
            parts.append(Interpolation())
            i = skip_interpolation(raw, i + 2)
        elif nxt == "u":
            end = raw.index("}", i)
            buf.append(chr(int(raw[i + 3 : end], 16)))
            i = end + 1
        elif multiline and nxt == "\n":
            # A trailing backslash joins the line to the next one.
            i += 2
        else:
            buf.append(ESCAPES.get(nxt, nxt))
            i += 2
    parts.append("".join(buf))
    return parts


def parse_literal(text, i):
    """Parses the string literal starting at i. Returns its parts, or None if it isn't a plain literal."""
    if text.startswith('"""', i):
        end = text.index('"""', i + 3)
        body = text[i + 3 : end]
        lines = body.split("\n")[1:]
        # The closing delimiter's indentation is stripped from every line.
        indent = len(lines[-1]) - len(lines[-1].lstrip(" "))
        body = "\n".join(line[indent:] for line in lines[:-1])
        return unescape(body, multiline=True)
    if text.startswith('"', i):
        j = i + 1
        while text[j] != '"':
            if text[j] == "\\" and text[j + 1] == "(":
                j = skip_interpolation(text, j + 2)
            else:
                j += 2 if text[j] == "\\" else 1
        return unescape(text[i + 1 : j], multiline=False)
    return None


def key_matcher(parts):
    """A regex matching the catalog key a literal produces."""
    if not any(isinstance(p, Interpolation) for p in parts):
        return re.compile(re.escape("".join(parts)))
    # With interpolations the key is a format string, so a literal % is written %%.
    pattern = "".join(
        PLACEHOLDER if isinstance(p, Interpolation) else re.escape(p.replace("%", "%%")) for p in parts
    )
    return re.compile(pattern)


def display(parts):
    return "".join("\\(…)" if isinstance(p, Interpolation) else p for p in parts)


def main():
    strings = json.loads(CATALOG.read_text(encoding="utf-8"))["strings"]
    problems = []
    checked = 0
    for path in sorted(ROOT.glob("Packages/*/Sources/**/*.swift")):
        text = path.read_text(encoding="utf-8")
        for match in OPENERS.finditer(text):
            line_start = text.rfind("\n", 0, match.start()) + 1
            if text[line_start : match.start()].lstrip().startswith("//"):
                continue
            parts = parse_literal(text, match.end())
            if parts is None:
                continue
            checked += 1
            matcher = key_matcher(parts)
            keys = [k for k in strings if matcher.fullmatch(k)]
            where = f"{path.relative_to(ROOT)}:{text.count(chr(10), 0, match.start()) + 1}"
            if not keys:
                problems.append(f"{where}: not in the catalog: {display(parts)!r}")
            elif not any(strings[k].get("extractionState") == "manual" for k in keys):
                problems.append(f"{where}: not marked \"extractionState\" : \"manual\": {keys[0]!r}")
    if checked == 0:
        print("Found no localized literals in Packages/*/Sources; the scan is broken.", file=sys.stderr)
        return 1
    if problems:
        print(f"{len(problems)} package string(s) need attention in {CATALOG.relative_to(ROOT)}:", file=sys.stderr)
        for problem in problems:
            print(f"  {problem}", file=sys.stderr)
        return 1
    print(f"All {checked} localized literals in Packages/*/Sources are in the catalog and marked manual.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
