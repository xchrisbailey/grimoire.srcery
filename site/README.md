# Product page

The [website](https://grimoire.srcery.computer/) is built with [Marrow](https://github.com/xchrisbailey/marrow) from `site/`. Preview it locally with:

```sh
marrow dev -r site --open
```

or build for production with:

```sh
marrow build -r site --clean --minify --strict
```

Keep product claims and installation requirements aligned with the root README. The fallback download links in `site/data/release.json` intentionally target `/releases`, not `/releases/latest`: beta releases are prereleases. Screenshots are copied from `docs/images`; brand SVGs come from `Brand`, and Geist and its OFL license come from `Resources/Fonts`. Refresh the copies in `site/assets/` when those sources change. No remote fonts, analytics or runtime services are required.

The preview picker progressively enhances a plain list of screenshots and captions. Keep all content readable without JavaScript, keyboard controls operable, focus visible and motion optional. Check desktop, tablet and phone widths, no-JavaScript and reduced-motion modes before publishing.

`.github/workflows/pages.yml` builds and deploys this site to the existing `github-pages` environment on site/script/workflow changes to `main`, or a manual run on `main`. GitHub Pages must remain configured to use Actions. Every Pages deploy replaces the whole site, and the installed app reads its Sparkle feed from `/appcast.xml` there, so `scripts/assemble-pages.sh` builds `site/` with Marrow together with the `appcast.xml` from the newest release that has one, and the workflow fails if none does. Never deploy `site/public/` alone. The release workflow deploys the same combination.

The two download links go to the latest DMG, with its version in the label, and `scripts/assemble-pages.sh` fills them in at deploy time by temporarily writing `site/data/release.json` from the feed's enclosure (restoring the fallback file on exit). No version is written in this folder. If you rework those elements in `site/content/index.hbs`, keep the `data-latest-dmg`, `data-dmg-label`, and `data-dmg-note` markers: the script fails the deploy when one is missing, rather than shipping a stale link. The FAQ's Releases link is unmarked and stays the route to older builds. No native app build is involved.
