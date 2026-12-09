# iPhone Fold QA Checklist

Run on a real foldable iPhone before each TestFlight beta that changes iPhone code.

Install the debug build with:

```sh
scripts/install-ios.sh --launch
```

## Project folders and relaunch

- [ ] Pick a folder with the system folder picker; confirm it appears in the sidebar and lists its Markdown pages.
- [ ] Open and edit a page, wait for autosave, then force-quit and relaunch; confirm the picked folder, selected project, open page, and edited text survive relaunch.
- [ ] **Project sync & parent-folder access (#150 device check):** Create a project on the Mac with an iCloud Drive folder, wait for it to appear on iPhone needing its folders, grant access to iCloud Drive (or a parent folder), confirm the folder connects without another pick, then **force-quit and relaunch** and confirm the descendant folder still opens and lists its pages automatically.
- [ ] **Revoked / lost folder access:** Revoke folder access (or remove the folder) and confirm the folder reports lost access with a **Grant Access…** button rather than appearing empty, and picking it again restores its pages.
- [ ] **Project editing sync:** Rename a project and change its icon and colour from the project switcher menu on iPhone; confirm the changes appear on the Mac (and vice versa).

## Creating and trashing pages

- [ ] **New Page:** Tap **New Page** in the sidebar toolbar (with plain and magic wording); confirm a page is created in the selected folder (or project root folder when no page is selected).
- [ ] **Folder template assignment:** Create a page in a folder with a Mac-assigned content template; confirm the sheet asks for a name and starts the page from the template with placeholders expanded.
- [ ] **Trash (#179 device check):** Move a page and a folder to Trash (via context menu and swipe action) on a real iPhone in both **iCloud Drive** and one other file provider (for example, **Working Copy** or **On My iPhone**); confirm the items move to Trash cleanly and any repair prompt (`Retry Reconciliation` / `Finish configuration removal…`) behaves as expected if interrupted.

## Editing

- [ ] Type, undo/redo, auto-pair brackets/quotes, continue lists on Return, and tap task checkboxes and links.
- [ ] Paste plain text, a URL over selected text (creating a Markdown link), and HTML from Safari (converting to Markdown).
- [ ] Trigger system Find & Replace, check spelling and grammar underlines, enable typewriter scrolling, and confirm the word count and reading time appear (including when "in focus mode" is chosen).
- [ ] Toggle Preview/Raw from the page toolbar; confirm the page renders in Preview and Raw, and each page remembers its mode after switching pages and relaunching.
- [ ] Open the page title headings menu (`toolbarTitleMenu`); confirm it lists the page's headings (or a disabled empty item when none exist) and tapping a heading scrolls and places the caret there.
- [ ] Confirm the page toolbar orders Preview/Raw, Commands, Share, and Find by priority, moving Find and Share into the overflow menu first when space is short (including in the vertical bar on the outer display and in landscape).

## Sharing

- [ ] Tap **Share** in the page toolbar (and from the overflow menu when space is short) and confirm it offers **Markdown**, **HTML**, and **PDF**.
- [ ] Share a page with unsaved edits and local images in **Markdown**, **HTML**, and **PDF**; confirm unsaved edits and referenced images appear in the exported output.
- [ ] From the iOS share sheet for each format (**Markdown**, **HTML**, **PDF**), confirm **Save to Files** saves a valid file with the expected filename and **Print** opens the system print sheet with the expected layout.
- [ ] Inspect the exported **PDF** output on the device; confirm page breaks avoid splitting blocks awkwardly, headers show the filename, and footers show page numbers (`1 / N`).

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

- [ ] Scroll partway down a long page with headings, quotes, lists, and code blocks in the real editor (`MarkdownTextView` with custom `MarkdownLayoutFragment`s), then fold, unfold, and rotate repeatedly; confirm the same page stays open and the reading position holds.
- [ ] Place the cursor, make a selection, and keep the software keyboard up while folding, unfolding, and rotating; confirm the cursor, selection, and keyboard session stay up.

## Background and external changes

- [ ] **Unsaved edits on background:** Edit a page without waiting for autosave, immediately switch to another app or lock the phone, and confirm the pending edits are saved to disk before suspension completes.
- [ ] **External changes on return:** Edit or open a page, send the app to the background, modify the file from another app or device (and also add/rename/delete a sibling page in the folder), and return to the foreground; confirm the sidebar catches up, clean open pages reload, dirty open pages surface the conflict banner (**Keep Mine** / **Load Theirs**), and externally deleted open pages show the deleted banner (**Restore** / **Close**) without recreating the file unless **Restore** is tapped.
- [ ] **iCloud Drive conflict versions:** Edit the same iCloud Drive page offline on two devices (or create an iCloud conflict version), bring both online, and open or resume the page on iPhone; confirm the conflict banner lists each unresolved iCloud conflict version (`Load <device/time>`), **Keep Mine** / **Load Current Disk** / **Load <version>** resolve cleanly, and the replaced text stays in kept versions.
- [ ] **Working Copy (#176 / #150 device check):** Open a repository folder from **Working Copy**, pull or switch branches / check out changes in Working Copy while Grimoire is open or backgrounded, and confirm the updates reach the open page and sidebar; confirm whether page identity (`st_dev` / `st_ino`) survives a Working Copy checkout and a device restart, and record the results on issue #176.

## Pages that aren't downloaded

- [ ] **iCloud Drive undownloaded pages & Remove Download:** In Files on an iCloud Drive project folder, tap **Remove Download** on both a closed page and an open page; confirm the sidebar shows `icloud.and.arrow.down`, an open page is never treated as deleted during eviction, opening an undownloaded page shows the cancellable downloading state, **Cancel** aborts and returns cleanly, offline download failure shows an error with **Retry**, and searching **Contents** does not trigger downloads of undownloaded pages.

## Accessibility and appearance

- [ ] Check Light and Dark appearance, larger Dynamic Type sizes, Reduce Transparency, and Increase Contrast.
