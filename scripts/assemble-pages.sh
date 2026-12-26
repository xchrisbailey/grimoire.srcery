#!/bin/sh
# Assembles the GitHub Pages site: builds site/ with Marrow plus the update feed.
#
# Every Pages deploy replaces the whole site, and the installed app reads its
# updates from appcast.xml there, so both workflows (release.yml and pages.yml)
# publish this directory and never site/ alone. This fails if the appcast is
# missing or isn't well-formed XML, so a site without a working feed can't ship.
# site/README.md is repo documentation, so it stays out of the published site.
#
# The page's download links are filled in here, at deploy time, from the feed's
# enclosure via site/data/release.json (restored on exit): the DMG URL becomes
# the href of every element marked data-latest-dmg, and the version (read from
# the Grimoire-<version>.dmg filename) goes into the elements marked
# data-dmg-label and data-dmg-note in the published index.html.
# site/data/release.json keeps fallback GitHub Releases values, so building
# site/ directly works offline or without an appcast. This fails if the enclosure
# isn't a Grimoire DMG release URL or if the built page lost a marker, so a stale
# link can't ship.
#
# Usage, from the repo root:  scripts/assemble-pages.sh <appcast.xml> <output dir>
set -eu

usage='usage: scripts/assemble-pages.sh <appcast.xml> <output dir>'
appcast=${1:?$usage}
out=${2:?$usage}
root=$(cd "$(dirname "$0")/.." && pwd)

[ -f "$appcast" ] || { echo "No appcast at $appcast; refusing to assemble a site without the update feed." >&2; exit 1; }
command -v xmllint >/dev/null || { echo "xmllint is not installed; it is needed to check the feed." >&2; exit 1; }
command -v marrow >/dev/null || { echo "marrow is not installed; it is needed to build the site." >&2; exit 1; }
command -v python3 >/dev/null || { echo "python3 is not installed; it is needed to write release data and check the output." >&2; exit 1; }
xmllint --noout "$appcast" || { echo "$appcast is not valid XML." >&2; exit 1; }

# The feed's one enclosure is the DMG; derive everything shown on the page from it.
url=$(xmllint --xpath 'string(//enclosure/@url)' "$appcast")
[ -n "$url" ] || { echo "$appcast has no enclosure URL; cannot link the latest DMG." >&2; exit 1; }
# The pattern limits the URL to characters that are safe in HTML and JSON.
# The newline check comes first because grep matches line by line.
case $url in
*'
'*) echo "The enclosure URL in $appcast spans several lines." >&2; exit 1 ;;
esac
printf '%s\n' "$url" | grep -Eq '^https://github\.com/xchrisbailey/grimoire\.srcery/releases/download/[A-Za-z0-9._-]+/Grimoire-[0-9A-Za-z.-]+\.dmg$' || {
	echo "The enclosure URL in $appcast is not a Grimoire DMG release URL: $url" >&2
	exit 1
}
version=${url##*/Grimoire-}
version=${version%.dmg}
if printf '%s\n' "$version" | grep -Eq '^[0-9]+(\.[0-9]+)*-beta\.[0-9]+$'; then
	name="beta ${version##*-beta.}"
else
	name=$version
fi
label="Download $name"
note="Grimoire $name for macOS 27 or later."

release_json="$root/site/data/release.json"
backup=$(mktemp)
cp "$release_json" "$backup"
trap 'cp "$backup" "$release_json"; rm -f "$backup"' EXIT

python3 - "$release_json" "$url" "$label" "$note" <<'PY'
import json, sys
from pathlib import Path

path, url, label, note = sys.argv[1:]
Path(path).write_text(
    json.dumps(
        {
            "dmg_url": url,
            "dmg_label": label,
            "dmg_note": note,
            "dmg_note_arrow": "↓",
        },
        indent=2,
        ensure_ascii=False,
    )
    + "\n",
    encoding="utf-8",
)
PY

marrow build -r "$root/site" -o "$out" --clean --minify --strict --stats

# Verify every marker took using substring counts (minified HTML collapses onto one line).
python3 - "$out/index.html" "$url" "$label" "$note" <<'PY'
import sys
from pathlib import Path

index_path, url, label, note = sys.argv[1:]
html = Path(index_path).read_text(encoding="utf-8")

expected_link = f'href="{url}" data-latest-dmg'
expected_label = f'<span data-dmg-label>{label}</span>'
expected_note = f'<p data-dmg-note>{note} <span aria-hidden="true">↓</span></p>'

links = html.count(expected_link)
labels = html.count(expected_label)
notes = html.count(expected_note)

if links < 2 or labels < 1 or notes < 1:
    sys.stderr.write(
        f"Built {index_path} is missing expected download markers "
        f"(links: {links}, labels: {labels}, notes: {notes}).\n"
    )
    sys.exit(1)
print(f"Verified download markers (links={links}, labels={labels}, notes={notes}).")
PY

marrow check -r "$root/site" -o "$out" --no-build --strict
cp "$appcast" "$out/appcast.xml"
