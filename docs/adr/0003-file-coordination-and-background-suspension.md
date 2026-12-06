# Coordinate access to the user's folders and suspend watching in the background

Every read and write in a project folder goes through `NSFileCoordinator`, on the Mac and the iPhone alike, so file providers (iCloud Drive, Working Copy, Dropbox) see Grimoire's saves and fetch files that aren't downloaded before they are read. This covers opening and saving pages, creating pages and folders, rename, move and trash, and template reads. App-private data (`VersionStore`, `projects.json`, themes, the semantic index) stays uncoordinated because no other app touches it.

Opening and saving a page become async and run off the main actor, because a coordinated read can wait seconds for a download and a coordinated write can wait for another app. The Mac keeps one synchronous, coordinated save for termination.

Each open page is an `NSFilePresenter` for its own file: it saves pending edits when another app asks to read the file, follows renames and moves made elsewhere, and handles deletion. `FolderWatcher` keeps watching folders for the sidebar. `Workspace.suspend()` saves, then removes every folder watcher and page presenter; `resume()` adds them back, rescans every folder and checks open pages against the disk. Only the iPhone app calls them, on scene-phase changes, because iOS can terminate an app that keeps presenters while suspended. The Mac keeps watching in the background.

Behaviour that follows from this:

- **Files that aren't downloaded:** on iOS 27.3 they are listed under their real names with status `notDownloaded`, not as `.icloud` placeholders (#150). The sidebar lists them with their status; opening one shows the page at once in a downloading state, cancellable, with an error and Retry if the download fails. Search skips them until they are local, so indexing never downloads a whole project.
- **Editing on two devices:** the existing content comparison (`ExternalChange`) decides between reload and the conflict banner. Opening a page and resuming also check `NSFileVersion` for unresolved iCloud conflict versions, which go through the same banner after a version is kept.
- **Deleted elsewhere while open:** Grimoire keeps a version, pauses autosave and shows a banner with Restore and Close, instead of recreating the file on the next save.

## Considered Options

- **Coordination on iOS only:** less change on the Mac, but the sandboxed Mac app has the same provider folders, and two code paths would leave the iPhone's behaviour untested by the macOS test suite.
- **Coordinated I/O kept synchronous on the main actor:** smallest change, but a download or a slow provider would freeze the editor.
- **iCloud's sync-pausing APIs** (`pauseSync`, `uploadLocalVersion(failOnConflict)`, `fetchLatestRemoteVersion`) for open pages: they only help in iCloud Drive, and the content comparison plus conflict versions already cover the cases v1 needs.

## Consequences

- `OpenDocument`'s open and save API becomes async, and callers that rely on a synchronous save (window close, termination) need the dedicated synchronous path.
- The work lands as separate tickets on the Mac first, alongside the app-shell extraction (ADR 0001), before any iPhone UI depends on it. Each branch gets the adversarial pass, because it touches saving and external-change handling.
- Working Copy behaviour, opening a descendant by path after relaunch, and identity across a device restart were not verified on a device (#150).
