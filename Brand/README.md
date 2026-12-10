# Brand

The source of truth is the [Grimoire brand book](https://claude.ai/artifact/CXpJJMMohhQYzsjoMMzq4D) (brand draft 1, decided 2026-09-30).

| File | What it is |
|---|---|
| `mark-dark.svg`, `mark-light.svg` | The ink tome mark (64×64) in Catppuccin Mocha and Latte. |
| `wordmark-dark.svg`, `wordmark-light.svg` | `grimoire` in Geist 800, outlined, with the pink ring and lavender dot over the i's and the peach Geist Mono `_` cursor. |
| `Grimoire.icon` | **Ink Tome** — the default Icon Composer app icon used by both app targets. Warm parchment spellbook with a terracotta leather clasp, cobalt ink-wave window, and gold four-point star over a deep slate-navy squircle (deepened for Dark appearance). |
| `LinenTome.icon` | **Linen Tome** — alternate Icon Composer app icon. Cobalt bookcloth hardcover with a debossed `#` emblem and terracotta silk bookmark on warm archival paper (dark graphite squircle in Dark appearance). |
| `ObsidianSpine.icon` | **Obsidian Spine** — alternate Icon Composer app icon. Matte graphite leather tome with a stitched cobalt spine, brushed copper clasp, and blind-debossed star seal on charcoal. |
| `OpenFolio.icon` | **Open Folio** — alternate Icon Composer app icon. Overhead open archival spread with abstract markdown lines, terracotta gutter ribbon, and fountain pen on warm archival paper (dark graphite squircle in Dark appearance). |
| `dmg-background.tiff`, `dmg-background-with-note.tiff` | The artwork behind the release DMG's Finder window: the mark and wordmark on the Mocha base, with an arrow between the app and Applications and a light plate behind each icon label (Finder draws labels in black). The second adds the plate for the ad-hoc DMG's "Read me first" note, so each DMG shows only plates for files it holds. A 1x and a 2x image in one TIFF, so it is sharp on Retina and non-Retina displays. Checked in, so packaging needs no renderer. |
| `dmg-layout.json` | The DMG window's position and size, icon size, and where each icon sits. `scripts/dmg-layout.py` writes it into the image and `scripts/dmg-background.swift` draws the arrow from it, so change it in one place. |
| `scripts/marks.py` | Regenerates `mark-dark.svg` and `mark-light.svg`. |
| `scripts/wordmark.swift` | Regenerates the wordmark from the bundled Geist fonts. |
| `scripts/dmg-background.swift` | Regenerates both TIFFs from `mark-dark.svg`, `wordmark-dark.svg` and `dmg-layout.json`, using AppKit, the bundled Geist font and `tiffutil`. |

Regenerate marks, wordmarks, and DMG artwork from the repo root:

```sh
python3 Brand/scripts/marks.py
swift Brand/scripts/wordmark.swift
swift Brand/scripts/dmg-background.swift
```

Each `.icon` bundle contains transparent-layer PNG artwork under `Assets/` and an `icon.json` manifest with Light and Dark `fill-specializations`, shadow, and Liquid Glass translucency; Clear and Tinted looks are synthesized by the system. Open any `.icon` bundle in Icon Composer (inside Xcode) to adjust glass, shadow, or per-appearance fills. Matching 1024×1024 squircle preview image sets (`AppIconPreview-InkTome`, `AppIconPreview-LinenTome`, `AppIconPreview-ObsidianSpine`, `AppIconPreview-OpenFolio`) live in `Resources/Assets.xcassets/`.

After changing `dmg-layout.json` or the artwork, run `scripts/package-mac.sh <label>` and open the DMG. The window is sized to the artwork, so a new window size means a new background.
