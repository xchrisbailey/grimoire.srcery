# iPhone Fold QA Checklist

Run on a real foldable iPhone before each TestFlight beta that changes iPhone code.

Install the debug build with:

```sh
scripts/install-ios.sh --launch
```

## Project folders and relaunch

- [ ] Pick a folder with the system folder picker; confirm it appears in the sidebar and lists its Markdown pages.
- [ ] Open a page read-only, then force-quit and relaunch; confirm the picked folder, selected project, and open page survive relaunch.
- [ ] **Project sync & parent-folder access (#150 device check):** Create a project on the Mac with an iCloud Drive folder, wait for it to appear on iPhone needing its folders, grant access to iCloud Drive (or a parent folder), confirm the folder connects without another pick, then **force-quit and relaunch** and confirm the descendant folder still opens and lists its pages automatically.
- [ ] **Revoked / lost folder access:** Revoke folder access (or remove the folder) and confirm the folder reports lost access with a **Grant Access…** button rather than appearing empty, and picking it again restores its pages.
- [ ] **Project editing sync:** Rename a project and change its icon and colour from the project switcher menu on iPhone; confirm the changes appear on the Mac (and vice versa).

## Folded (outer display)

- [ ] Portrait: `NavigationSplitView` collapses to one screen at a time (sidebar, then page).
- [ ] Landscape: sidebar and page remain usable; toolbar adapts cleanly without clipping or overlapping controls.
- [ ] Long page scrolls smoothly with expected margins and typography.

## Unfolded (inner display)

- [ ] Portrait: sidebar and page sit side by side.
- [ ] Landscape: sidebar and page sit side by side; toolbar adapts cleanly.

## Partly open and rotation

- [ ] Hold partly open (flex / tabletop angles) in portrait and landscape; layout, scrolling, and toolbars remain usable without overlapping the fold or camera regions.
- [ ] Rotate across portrait and landscape on both the outer and inner displays; confirm no clipped content or stuck navigation state.

## Preserving state across fold and unfold

- [ ] Scroll partway down a long page with headings, quotes, lists, and code blocks, then fold and unfold repeatedly; confirm the same page stays open and the reading position holds with TextKit 2 layout fragments.
- [ ] Once editing is enabled: place the cursor, make a selection, and keep the software keyboard up while folding and unfolding; confirm the cursor, selection, and keyboard stay up.

## Background and external changes

- [ ] Edit or open a page, send the app to the background, modify the file from another app or device, and return to the foreground; confirm the page catches up (reloads clean pages or surfaces the conflict banner without data loss).

## Accessibility and appearance

- [ ] Check Light and Dark appearance, larger Dynamic Type sizes, Reduce Transparency, and Increase Contrast.
