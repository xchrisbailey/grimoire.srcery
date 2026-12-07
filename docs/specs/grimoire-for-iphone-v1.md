# Grimoire for iPhone v1

Status: specified, not started.

Published as [Spec: Grimoire for iPhone v1](https://github.com/xchrisbailey/grimoire.srcery/issues/153), labeled `ready-for-agent`.

This is the canonical implementation spec. The completed [Grimoire for iPhone v1 map](https://github.com/xchrisbailey/grimoire.srcery/issues/135) and its resolution comments record the decisions and their rationale. ADR 0001 (shared app shell), ADR 0002 (project sync) and ADR 0003 (file coordination and background suspension) apply throughout.

## Problem Statement

Grimoire only runs on the Mac. A writer away from their desk can't open, read or edit the pages in their projects, and the iPhone app is a placeholder that only proves the shared packages compile for iOS.

The foldable iPhone makes the gap sharper. Folded, it is a phone for quick capture and small edits; unfolded, it is a screen large enough to browse a project and write at length. A writer expects the same projects, the same settings and the same editor in both states and on the Mac, without managing any of it by hand.

## Solution

A native iPhone app for the daily writing loop, sharing the Mac's engine and app shell:

- open project folders with the system folder picker, and browse them in the sidebar;
- edit pages in the same Markdown engine as the Mac, with the block menu, the command palette, Preview/Raw, and a format bar above the keyboard;
- keep each project's shared settings and the app's settings in step with the Mac through project sync, while the pages themselves move through whichever service holds their folder;
- read and write through file coordination, so iCloud Drive, Working Copy and other providers see Grimoire's saves and pages that aren't downloaded arrive when opened.

It is designed for the foldable iPhone. Unfolded, the sidebar and the page sit side by side; folded, the same layout collapses to one screen at a time, and folding or unfolding never loses the page, the cursor or the reading position. A regular iPhone behaves like the folded state.

## User Stories

### Projects and folders

1. As a writer, I want to add a project folder with the system folder picker, so that I can open the same folders I use on the Mac.
2. As a writer, I want projects I made on the Mac to appear on my iPhone, so that I don't set them up twice.
3. As a writer, I want a project that arrived from the Mac to tell me it needs its folders, so that I know to connect them once on this device.
4. As a writer, I want a project folder in iCloud Drive to connect itself when I've already given Grimoire access to a parent folder, so that I pick as few folders as possible.
5. As a writer, I want my folders to stay connected across relaunches, so that I don't pick them again every time.
6. As a writer, I want Grimoire to tell me when it has lost access to a folder, and let me pick it again, so that a revoked permission doesn't look like missing pages.
7. As a writer, I want to rename a project and change its icon and colour from its menu in the sidebar, so that projects look the same on both devices.
8. As a writer, I want the sidebar to show my folders and pages as they are on disk, so that it matches Files and the Mac.

### Pages that aren't downloaded

9. As a writer, I want pages that aren't downloaded from iCloud to appear in the sidebar with a download indicator, so that my project looks complete.
10. As a writer, I want opening a page that isn't downloaded to show it at once in a downloading state, so that I know it's coming.
11. As a writer, I want to cancel a download I started by mistake, so that I'm not stuck waiting.
12. As a writer, I want a clear error and a Retry when a download fails, for example offline, so that I can try again later.
13. As a writer, I want search to skip pages that aren't downloaded, so that searching doesn't download my whole project.

### Layout and folding

14. As a writer on the unfolded screen, I want the sidebar and the page side by side, so that I can move between pages while writing.
15. As a writer on the folded screen, I want one screen at a time, the sidebar then the page, so that the page gets the full width.
16. As a writer, I want folding and unfolding to keep the open page, the cursor, any selection and the reading position, so that I can change how I hold the phone mid-sentence.
17. As a writer, I want the keyboard to stay up through a fold or unfold, so that I can keep typing.
18. As a writer, I want the app to work in landscape and when the phone is partly open, so that it suits however I'm holding it.
19. As a writer on a regular iPhone, I want the folded layout, so that the app works on any iPhone.

### Editing

20. As a writer, I want pages to look and behave like they do on the Mac, so that I trust the iPhone with real writing.
21. As a writer, I want a format bar above the keyboard with Blocks, Heading, Bold, Italic, List, To-do, Link, Code, Undo and Redo, so that common Markdown is one tap away.
22. As a writer, I want a Done button pinned at the end of the format bar, so that I can put the keyboard away.
23. As a writer, I want typing "/" at the start of a line or after a space to open the block menu above the keyboard, so that inserting blocks works as on the Mac.
24. As a writer, I want the format bar's Blocks button to open the block menu too, so that I can open it without typing.
25. As a writer, I want to filter the block menu by typing after "/", so that I find a block quickly.
26. As a writer, I want the block menu to turn the current line into a heading, list, to-do or quote, and to insert a code block, table or divider, so that I can shape a page without typing Markdown syntax.
27. As a writer, I want the keyboard to stay up while the block menu is open, so that picking a block doesn't interrupt typing.
28. As a writer, I want a Block menu when I long-press a line, with Turn Into, Duplicate, Move Up, Move Down and Delete, so that I can do what the Mac's block handle does.
29. As a writer, I want brackets, quotes and Markdown markers to pair as I type, so that editing matches the Mac.
30. As a writer, I want to tap a link to open it, so that links in my notes work.
31. As a writer, I want pasted text, URLs and HTML to become Markdown, so that what I paste fits the page.
32. As a writer, I want the system find bar for the current page, so that I can find and replace in a page.
33. As a writer, I want spelling and grammar checking, so that I catch mistakes.
34. As a writer, I want typewriter scrolling when I turn it on, so that the line I'm writing stays in view.
35. As a writer, I want the word count and reading time, so that I know how long the page is.
36. As a writer, I want my changes saved automatically, so that I never lose writing.
37. As a writer using a hardware keyboard, I want the Mac's shortcuts for the command palette, Quick Open and Jump to Heading, so that I can work fast.

### Preview, headings and the command palette

38. As a writer, I want a Preview/Raw toggle in the page's toolbar, so that I can read the rendered page.
39. As a writer, I want each page to remember whether I left it in Preview or Raw, so that it reopens the way I read it.
40. As a writer, I want the page title's menu to list the page's headings, so that I can jump through a long page.
41. As a writer, I want a Commands button that opens the command palette as a sheet with its search field focused, so that every command is a search away.
42. As a writer, I want the command palette to look and work the same folded and unfolded, so that I don't relearn it.
43. As a writer, I want the toolbar's least important buttons to move into its overflow menu when space is short, so that the important ones stay visible.

### Search

44. As a writer, I want one search field in the sidebar, so that there is one place to look for things.
45. As a writer, I want its Pages scope to find a page by name, so that I can open any page quickly.
46. As a writer, I want its Contents scope to search inside every page, so that I can find where I wrote something.
47. As a writer, I want a content result to open the page at the match, so that I land on what I searched for.

### Creating pages

48. As a writer, I want a New Page button in the sidebar's toolbar, so that I can start writing in the selected folder.
49. As a writer, I want a new page in a folder with a content template to start from that template, so that pages made on my iPhone match pages made on my Mac.

### Changes from elsewhere

50. As a writer, I want a page I'm not editing to update when it changes on another device or in another app, so that I see the latest text.
51. As a writer, I want a conflict banner when a page changes elsewhere while I have unsaved edits, so that neither version is lost silently.
52. As a writer, I want iCloud's conflicting versions of a page to appear in the same banner, so that edits made offline on two devices don't vanish.
53. As a writer, I want a banner with Restore and Close when a page I have open is deleted elsewhere, so that Grimoire doesn't silently recreate a file I deleted on purpose.
54. As a writer, I want Grimoire to keep a version before it replaces my text for any of these reasons, so that I can always get it back.
55. As a writer, I want Grimoire to catch up on changes made while it was in the background, so that what I see is current when I come back.
56. As a writer, I want my pending edits saved when I leave the app, so that switching apps never loses writing.

### Kept versions

57. As a writer, I want to browse a page's kept versions as a list, see what changed in each, and restore or copy one, so that I can undo a bad change.

### Apple Intelligence

58. As a writer with Apple Intelligence, I want Writing Tools on my selection, so that I can proofread and rewrite as on the Mac.
59. As a writer with Apple Intelligence, I want the block menu's AI actions, with the result streamed into the page and kept or discarded, so that I can draft with the same actions as on the Mac.
60. As a writer without Apple Intelligence, I want those actions hidden or explained, so that I'm not offered things that can't work.

### Sharing

61. As a writer, I want a Share button that sends the page as Markdown, HTML or PDF, so that I can send or print it from my phone.

### Settings

62. As a writer, I want a Settings sheet from a gear in the sidebar's toolbar, with the same sections as the Mac, so that I find settings where I expect them.
63. As a writer, I want settings I change on one device to apply on the other, so that both behave the same.
64. As a writer, I want Settings on iPhone to show only what applies to the iPhone, so that it isn't cluttered with Mac-only options.
65. As a writer, I want settings the iPhone doesn't show to stay as I set them on the Mac, so that the iPhone never undoes them.
66. As a writer, I want to choose the editor theme, so that pages look the way I like.
67. As a writer, I want the iPhone to use the default theme when my chosen theme was imported on the Mac, so that pages still look right.
68. As a writer, I want the editor's text to follow my Dynamic Type size, so that it's readable without a separate setting.
69. As a writer, I want plain or magic wording to apply on the iPhone as on the Mac, so that the vocabulary matches.

### Shipping

70. As the developer, I want to install a development build on my phone from the Mac, so that I can try changes on the real device.
71. As the developer, I want each beta tag to send the iPhone app to TestFlight alongside the Mac DMG, once iPhone shipping is turned on, so that both apps release together.

## Implementation Decisions

### Platform and targets

- The iPhone app targets iOS 27.1, so fold APIs need no availability checks. The Mac target and the packages' platform minimums stay as they are.
- Both apps share one bundle identifier, one marketing version and one build number. A `v*` tag means the same code on both.
- The app is iPhone-only in v1. iPad gets whatever the adaptive layout gives.

### Order of work

The work lands in this order, each step leaving the Mac working:

1. **Shell extraction (ADR 0001):** logic with no views moves into the `GrimoireShell` package and the SwiftUI views into a folder compiled into both apps. The Mac app is unchanged in behaviour.
2. **Editor controller extraction (#139):** the editor controller's logic moves into shared code behind the `EditorTextView` protocol, with a `MarkdownTextView` per platform. The Mac editor is unchanged in behaviour.
3. **File coordination and suspension (ADR 0003):** separate tickets, landing on the Mac first.
4. **Project sync (ADR 0002):** the Mac side and the shared store.
5. **The iPhone app:** layout, editing, settings, shipping.

### Shared app shell

- `GrimoireShell` holds window state, file actions, the command palette's command model and platform-neutral commands, and project search. Ask moves there too, though the iPhone doesn't use it in v1.
- Shared views (sidebar, palette view, editor area, shared settings panes) are compiled into both apps. Remaining platform calls use SwiftUI equivalents (`fileImporter`, `fileExporter`, `openURL`, `.alert`) or small `#if os(macOS)` blocks.
- Strings in `GrimoireShell` are entered in the string catalog by hand, as the `package-strings` check enforces.

### Layout and fold behaviour

- The root is a `NavigationSplitView`: the sidebar (project folders and pages) and the page. Unfolded, both columns show; folded and on a regular iPhone, it collapses to a stack.
- Nothing in the app branches on size class or fold state. Columns, and vertical or horizontal bars, are left to the system, which is what keeps view state through a fold. The #142 prototype confirmed this.
- Preview/Raw is a toggle on the page, not a side-by-side arrangement. v1 uses no `ArrangementView`, reserved regions or hinge APIs.

### Toolbars, search and the command palette

- **Page toolbar**, in priority order: Preview/Raw, Commands, Share, Find. The iOS 27.1 vertical bar is adopted on the outer display and in landscape, with `visibilityPriority` deciding what moves into the overflow menu first.
- **Sidebar toolbar:** New Page and the Settings gear.
- **Search:** one `.searchable` field in the sidebar with two scopes. **Pages** matches page names (Quick Open on the Mac). **Contents** searches inside pages (Find in Project), and its results open the page at the match.
- **Command palette:** a sheet with the search field focused and the command list below, the same in every fold state. On a hardware keyboard, the Mac's shortcuts open the palette, Quick Open and Jump to Heading.
- **Jump to Heading:** the page title's menu (`toolbarTitleMenu`) lists the page's headings.
- Labels follow the user's wording setting (plain or magic wording).

### The iPhone editor

- The shared editor controller runs on a `UITextView` subclass with the shared TextKit 2 layout fragments (#139).
- **Format bar** (the keyboard's input accessory, from the #143 prototype): a horizontally scrolling row of Blocks, Heading, Bold, Italic, List, To-do, Link, Code, Undo and Redo, with Done pinned at the trailing end. Its actions go through the shared controller, so they are the same edits the Mac makes.
- **Block menu:** opened by the Blocks button, or by typing "/" at the start of a line or after a space. It shows in the accessory area above the keyboard, which stays up, and filters as the user types after "/". It holds Turn Into, Insert (code block, table, divider) and the Apple Intelligence actions. Choosing an item removes the typed "/query".
- **Block actions:** there is no block handle on iPhone. A long-press edit menu (`textView(_:editMenuForTextIn:suggestedActions:)`) leads with a **Block** submenu: Turn Into, Duplicate, Move Up, Move Down and Delete. Table operations, spelling suggestions and Apple Intelligence actions also go in the edit menu, with the item list built by shared code.
- **In v1 from the Mac editor:** auto-pairing, link taps, paste of text, URLs and HTML as Markdown, system find (`UIFindInteraction`), built-in spelling and grammar, typewriter scrolling, word count and reading time, and per-page Preview/Raw memory.
- **Text size** follows Dynamic Type. The editor's Core Text fonts scale with it, and there is no text size setting on iPhone.
- **Hardware keyboard:** only the editor's own bindings (indent, block menu navigation) via `UIKeyCommand`, plus the palette shortcuts above.

### Project folders and access

- A folder is picked with `fileImporter` for `.folder` and kept with a device-only bookmark, resolved on each launch and refreshed when stale. Security-scoped access is held while the project is open, as on the Mac.
- A project from the Mac arrives needing its folders. For a folder in iCloud Drive, the synced path relative to the iCloud Drive root lets the iPhone open it without another pick once the user has given access to a parent folder (#150 confirmed this within a session). Other providers need one pick per device.
- If a bookmark can't be resolved or access was revoked, the sidebar says so for that folder and offers to pick it again.

### File coordination and the background (ADR 0003)

- Every read and write in a project folder goes through `NSFileCoordinator`, on both platforms: opening and saving pages, creating pages and folders, rename, move and trash, and template reads. App-private data (kept versions, the projects file, themes, the semantic index) is not coordinated.
- Opening and saving a page are async and run off the main actor. The Mac keeps one synchronous, coordinated save for termination.
- An async save records as saved only the text it wrote, so text typed while a write waits stays unsaved and is written next. A page open that finishes after another page was selected is discarded.
- Every other read in a project folder is coordinated too, including content search indexing, the semantic index, images in an exported page, and git baselines.
- Each open page is an `NSFilePresenter` for its own file. It saves pending edits when another app asks to read the file, follows renames and moves made elsewhere, and handles deletion. `FolderWatcher` keeps watching folders for the sidebar.
- `Workspace.suspend()` saves, then removes every folder watcher and page presenter. `resume()` adds them back, rescans every folder, and checks open pages against the disk. The iPhone app calls them when the scene moves to the background and back; the Mac never does.
- `suspend()` waits for its writes to land before removing presenters. On iOS it holds background execution time until they do.
- A coordinated move made by Grimoire passes the moving page's presenter, so the page follows its own move once.

### Changes from elsewhere

- The existing content comparison decides between reloading (no unsaved edits) and the conflict banner (unsaved edits), with a version kept before any replacement.
- Opening a page and resuming also check for unresolved iCloud conflict versions, which go through the same banner after a version is kept.
- Each iCloud conflict version is kept as a version, and they are marked resolved only after the user chooses, so several versions, or one on top of an ordinary conflict, are never dropped.
- A page deleted elsewhere while open keeps a version, pauses autosave, and shows a banner with Restore (save it back) and Close. The next autosave no longer recreates the file silently. This applies on the Mac too.
- In that deleted state no save path writes the file: not autosave, closing the page, quitting, or suspending. Only Restore does.

### Pages that aren't downloaded

- On iOS 27.3, a page that isn't downloaded is listed under its real name with a downloading status of not downloaded; there are no `.icloud` placeholders (#150). The file scanner keeps such files and records their status.
- The sidebar marks them with an SF Symbol such as `icloud.and.arrow.down` in the muted text token.
- Opening one shows the page at once in a downloading state that can't be edited and can be cancelled. A coordinated read downloads it. If the download fails, the page shows an error with Retry.
- Content search skips pages until they are downloaded.
- Removing a download is never treated as a deletion: a page that briefly drops out of a listing while it is evicted, or whose presenter reports the eviction, keeps its state and shows no deleted banner.

### Project sync (ADR 0002)

- Projects and settings sync through iCloud key-value storage, one key per project and one per setting, behind a small key-value store protocol so tests can use an in-memory store.
- **Syncs per project:** name, icon, colour, per-project overrides, project dictionary, folder template assignments, folder names and aliases, and each iCloud Drive folder's path relative to the iCloud Drive root.
- **Stays per device:** folder bookmarks, last known paths, expanded folders, the last opened page, pending lifecycle operations, and loose files.
- **Settings:** everything that exists on both platforms syncs. Text size and Mac-only settings stay on their device.
- Within a project, the last writer wins, except the project dictionary, which merges as a set.
- Device-only changes (the last opened page, expanded folders, a refreshed bookmark) never count as a project edit when deciding which device wrote last.
- Deleting a project leaves a deletion marker in the store, so a device that was asleep doesn't upload it again.
- On the first sync, projects combine by ID. For each setting, a value already in the store wins; otherwise this device uploads its own.
- A project that arrives from another device and has no folders connected here is kept in its own synced-project store, not in the projects file, until its folders are connected. Rolling back to an earlier release then never meets a folder without a bookmark.
- On the Mac, a project made on the iPhone shows that it needs its folders, as it does on the iPhone.
- The iCloud-relative path is computed when a folder is added and kept current after Grimoire renames or moves it. The parent-folder access used to connect iCloud Drive folders automatically is a device-only bookmark.
- The Unsorted project and each folder template assignment's status (active or unresolved) stay per device.
- Both apps use the same iCloud key-value store identifier.
- Both apps carry the iCloud entitlement. The Developer ID Mac build embeds a stored provisioning profile, and the Mac stays on manual signing.

### Settings

- An in-app sheet from the gear in the sidebar's toolbar: a list of the Mac's sections (General, Editor, Appearance, Spelling, Intelligence, New Pages), each opening a form, built from the shared settings panes.
- Only settings for features in v1 appear. Shortcuts, line numbers, focus mode and the image-paste options are hidden, and hidden settings pass through sync unchanged.
- **Themes:** choosing a theme is in. If the synced choice names a theme imported on the Mac, the iPhone uses the default theme for that appearance.
- Per-project overrides apply on iPhone but are edited only on the Mac. Project name, icon and colour are edited from the project's menu in the sidebar.
- **Restore Defaults** on a device resets only the settings that device shows, so the iPhone can't reset Mac-only settings such as line numbers.
- **Fonts:** if the synced prose or code font isn't installed on a device, it uses the default font for that role.
- **Word count:** on iPhone, which has no focus mode, the "in focus mode" choice shows the count always, without changing the synced value.

### Features in v1 (#145)

- **Apple Intelligence:** system Writing Tools (`writingToolsBehavior`) and the block menu's AI actions with the streamed insert to keep or discard, on the shared intelligence and planning code. Hidden or explained on devices without Apple Intelligence.
- **Content templates:** a new page in a folder with a folder template assignment starts from its content template, with placeholders expanded, through the same document creation as the Mac.
- **Share:** Markdown, HTML and PDF through `ShareLink`, using the shared HTML renderer. PDF needs the page printer's WebKit pagination on iOS. Print and Save to Files come from the share sheet.
- **Kept versions:** kept automatically as on the Mac, and browsed as a list leading to a diff with Restore and Copy. Versions stay per device.
- **Find in Project**, as the sidebar search's Contents scope.
- **Other loop features:** Trash and repair prompts, and plain or magic wording.

### Shipping (#146)

- **Development:** a script installs a debug build on a connected or networked iPhone with `devicectl`.
- **Betas:** the `v*` tag that packages the Mac DMG also archives the iPhone app and uploads it to TestFlight for internal testers. The iPhone job is skipped until the repository variable `SHIP_IOS` is set.
- **CI signing:** the Apple Distribution certificate as a stored `.p12` and an App Store provisioning profile as a stored secret, with manual signing, uploaded with the existing App Store Connect API key. No CI run creates a certificate.
- The iPhone app's App Store Connect record is created once by hand. The release guide documents the setup when the workflow is built.

## Testing Decisions

A good test drives a module through its public interface and asserts what a user or a caller can observe: the text of a page, what the sidebar lists, which banner is showing, what a synced store holds. It does not assert private state or the order of internal calls.

The test seams, agreed for this spec:

1. **`GrimoireShell`**, with `swift test` on macOS. The main seam: window state, file actions, the command model, search (both scopes), the Settings model (which settings show, pass-through of hidden ones, the theme fallback), and opening a page at a search match.
2. **The shared editor controller behind `EditorTextView`**, with a fake text view in `swift test`: format bar actions, the block menu (opening on "/", filtering, removing the query on a choice), block actions (Turn Into, Duplicate, Move Up/Down, Delete), auto-pairing, paste conversion, and the streamed AI insert. The real `UITextView` gets a thin check in the iOS test step.
3. **`Workspace` and `OpenDocument`** for ADR 0003, on macOS against temporary folders: coordinated reads and writes, a page presenter saving when asked and following a move, `suspend()` and `resume()` with changes made while suspended, the deleted-elsewhere banner with Restore and Close, conflict versions through the banner, and downloading states. The existing open-document, workspace, external-change and lifecycle save tests are the prior art.
4. **Project sync**, through the key-value store protocol with an in-memory store. Two stores stand in for the Mac and the iPhone: last writer wins per project, the project dictionary merges as a set, per-device fields never leave the device, hidden settings pass through unchanged, and a project arriving without its folders is reported as needing them.
   Also: a device-only change never undoes a rename from the other store, a deleted project stays deleted when the other store comes back, first sync combines projects and keeps stored settings, and Restore Defaults on one store leaves the other store's hidden settings alone.

Further:

- `scripts/check.sh` gains one iOS step that runs an iOS unit-test target on the iPhone Duo simulator, covering only iPhone-only code: the `UITextView` subclass and the UIKit glue.
- No UI tests in v1.
- `docs/qa/iphone.md` holds a short manual checklist, run on the real foldable before each TestFlight beta that changes iPhone code: folded, unfolded, partly open, rotation, editing and the reading position through a fold or unfold with the real editor, the keyboard staying up, and suspend and resume with an external change.
- Timing tests use the budget helper, and package strings are in the catalog, as the lints enforce.

## Out of Scope

- iPad-specific design, multiple windows and Stage Manager.
- `ArrangementView`, reserved regions and hinge APIs; editor and preview side by side.
- Full hardware-keyboard parity with the Mac, and custom keyboard shortcuts.
- Image AI actions (alt text, Image to Markdown), image paste, and camera capture of paper notes.
- Managing content templates (assigning, authoring, recovery) and importing themes: Mac-only.
- Ask (semantic Q&A over a project).
- Tab navigation between table cells (tables stay editable as text), focus mode, line numbers in Raw, code block chrome, and the block handle.
- The project dictionary in spelling on iPhone (#139).
- Opening loose files shared from other apps.
- iCloud's sync-pausing APIs for open pages.
- External TestFlight testers and an App Store release.
- Mac feature work beyond the extractions, ADR 0003, and the Mac side of project sync.

## Further Notes

### Unverified on a device (#150)

- Whether Working Copy pulls and checkouts reach a file presenter, and whether page identities survive a checkout.
- Opening a descendant folder by path after a relaunch. Same-session access works and the parent bookmark resolves after relaunch, so this is likely.
- Identity across a device restart.

The tickets that build folder access and file coordination should confirm these on the device.

### Watch during implementation

- After Remove Download, a page briefly dropped out of a folder listing on iOS 27.3. Treat a page that disappears for a moment during eviction as an edge case for the rescan, not as a deletion.
- The reading position held through a fold with a plain `UITextView`. The real editor's custom layout fragments need the same check, which the QA checklist covers.

### Decision provenance

#136 and #140 (research), #137 (AppKit inventory), #138 and ADR 0001 (shell), #139 (editor controller), #141 and ADR 0002 (project sync), #142 (unfolded layout prototype), #143 (folded editing prototype), #144 (toolbars and palette), #145 (feature ruling), #146 (shipping), #147 (iOS 27.1), #148 and ADR 0003 (file coordination), #149 (undownloaded pages), #150 (device checks), #151 (Settings), #152 (testing).