# iPhone Fold QA Checklist

Run on a real foldable iPhone before each TestFlight beta that changes iPhone code.

Install the debug build with:

```sh
scripts/install-ios.sh --launch
```

## Project folders and relaunch

- [ ] Pick a folder with the system folder picker; confirm it appears in the sidebar and lists its Markdown pages.
- [ ] Open a page read-only, then force-quit and relaunch; confirm the picked folder, selected project, and open page survive relaunch.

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
