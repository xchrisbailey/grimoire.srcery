# How iOS 27 gives an app access to folders

Research for #140 (child of map #135, "Grimoire for iPhone v1"). Written 2026-12-04 against the iPhoneOS 27.2 SDK in Xcode.

## Answer in brief

- **Picking:** `UIDocumentPickerViewController(forOpeningContentTypes: [.folder])`, or SwiftUI `.fileImporter(allowedContentTypes: [.folder])`, returns a security-scoped URL. That URL gives recursive read and write access to the folder, including files added later. This has worked since iOS 13. The iOS 26 and 27 SDKs add no new folder-access API.
- **Keeping access:** call `startAccessingSecurityScopedResource()`, then save a bookmark with `bookmarkData(options: .minimalBookmark …)`. On the next launch, resolve it with `URL(resolvingBookmarkData:…)`. iOS bookmarks have no `.withSecurityScope` option; the scope travels with the bookmark implicitly. The user can revoke access in Settings › Privacy & Security › Files & Folders, so every resolve or `startAccessing…` call can fail.
- **Across devices:** treat a bookmark as valid only on the device that made it. Apple never says a bookmark resolves on another device. The Mac and iOS create them with different options, and the underlying paths differ. Sync a portable description of the folder and ask for access once on each device.
- **Watching:** iOS has no FSEvents. `NSFilePresenter` on the folder sees only changes made through `NSFileCoordinator`: Files, other well-behaved apps, iCloud and File Provider syncing. It doesn't see raw POSIX writes. A presenter **must be removed when the app goes to the background and added again when it returns to the foreground**. If it isn't, the system can terminate the app to prevent a deadlock.
- **Reading and writing:** Apple requires every read and write of picked-folder content to be coordinated. Coordinated reads are also what trigger downloads from iCloud and File Provider extensions. A coordinated write is what tells a provider such as Working Copy that a file changed.
- **iCloud placeholders:** files in iCloud Drive that aren't downloaded show up during enumeration as hidden `.<name>.icloud` placeholders. Check `ubiquitousItemDownloadingStatus`, and either call `startDownloadingUbiquitousItem(at:)` or open the file with a coordinated read. iOS 26 also added sync controls (pause sync, fail an upload on a conflict) that bear on editing the same file on the Mac and the iPhone.
- **Suspension and relaunch:** security scope belongs to the process. It survives suspension and is gone after termination, so resolve the bookmark again on relaunch. Watching doesn't continue in the background, so after returning to the foreground re-add the presenter and rescan, because changes made while away aren't replayed.

## 1. Picking a folder

**UIKit.** Create `UIDocumentPickerViewController(forOpeningContentTypes: [.folder])`. Optionally set `directoryURL` to choose where the picker starts. On Done, `documentPicker(_:didPickDocumentsAt:)` receives security-scoped URLs. "The URL lets your app recursively access the directory and all of its contents, which includes accessing any new items you add to the directory in the future." `UIDocumentBrowserViewController` can't pick folders. ([Providing access to directories](https://developer.apple.com/documentation/uikit/providing-access-to-directories); folder picking was introduced in [WWDC19 session 719](https://developer.apple.com/videos/play/wwdc2019/719/))

**SwiftUI.** `.fileImporter(isPresented:allowedContentTypes:allowsMultipleSelection:onCompletion:)` with `[.folder]` "provides security-scoped URLs. Call the `startAccessingSecurityScopedResource` method to access or bookmark the URLs." `fileDialogDefaultDirectory(_:)` (iOS 17+) sets where it starts. ([fileImporter](https://developer.apple.com/documentation/swiftui/view/fileimporter(ispresented:allowedcontenttypes:allowsmultipleselection:oncompletion:)), [fileDialogDefaultDirectory](https://developer.apple.com/documentation/swiftui/view/filedialogdefaultdirectory(_:)))

**Which locations can be picked.** iCloud Drive, On My iPhone, and File Provider apps that support folder picking. Working Copy supports it: its manual says other apps can "edit Working Copy files and directories in-place". Some providers, such as Google Drive and OneDrive, offer only file-level access, so their folders can't be picked. ([Working Copy manual §6](https://workingcopy.app/manual/viewing-editing/), [Textastic's list of providers that support folders](https://www.textasticapp.com/v10/manual/integration_other_apps/external_files_folders.html). Both are third-party pages, not Apple's.)

**Nothing new in 26 or 27.** I searched the iPhoneOS 27.2 SDK headers (`UIDocument*.h`, `NSURL.h`, `NSFileCoordinator.h`, `NSFilePresenter.h`, `NSFileManager.h`) for `ios(26` and `ios(27`. They add no folder-access API. The only file-related additions are the iOS 26 ubiquitous sync controls (§5) and `UIDocument.didMoveToWritableLocationNotification`.

## 2. Security-scoped bookmarks

**Creating a bookmark.** Call `startAccessingSecurityScopedResource()` first, then `url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)`. ([Providing access to directories](https://developer.apple.com/documentation/uikit/providing-access-to-directories))

- `NSURLBookmarkCreationWithSecurityScope` and `NSURLBookmarkResolutionWithSecurityScope` are `API_UNAVAILABLE(ios)`. On iOS the scope is carried implicitly. (`NSURL.h` in iPhoneOS27.2.sdk; [withSecurityScope](https://developer.apple.com/documentation/foundation/nsurl/bookmarkcreationoptions/withsecurityscope) is listed as macOS-only.)
- The `UIDocumentPickerViewController` page says to "pass in the `withSecurityScope` option". That is wrong for iOS: the option doesn't compile there.
- **Opting out of implicit scope.** `NSURLBookmarkCreationWithoutImplicitSecurityScope` and `NSURLBookmarkResolutionWithoutImplicitStartAccessing` (iOS 14.2+) stop resolution from starting access on its own. A [forum report](https://developer.apple.com/forums/tags/files-and-storage?page=14) describes iOS bookmark resolution doing exactly that. Apple recommends calling start and stop explicitly and balancing them.

**Resolving a bookmark.** `URL(resolvingBookmarkData:options:relativeTo:bookmarkDataIsStale:)`. If `isStale` is true, the folder moved or was renamed: recreate the bookmark while access is active.

**Revocation.** "After selecting a directory from the document picker, your app appears in Settings > Privacy > Files and Folders … users can revoke or restore permission for each app at any time." `startAccessing…`, reads and writes can all fail, and this is "especially true when saving and resolving bookmarks." ([Providing access to directories § Respond to permission changes](https://developer.apple.com/documentation/uikit/providing-access-to-directories))

**Leaks.** Every `startAccessing…` that returns true must be balanced by a stop. Unbalanced calls leak kernel resources until the app "loses its ability to add file-system locations to its sandbox … until relaunched." ([startAccessingSecurityScopedResource](https://developer.apple.com/documentation/foundation/url/startaccessingsecurityscopedresource()), `NSURL.h`)

**Across relaunch.** A bookmark is the supported way to keep access across launches. `NSURL.h` says a bookmark "usually continues to work if the user moves or renames the resource, or if the user relaunches your app or restarts the system." A file reference URL or path is not safe to store between launches. ([File System Programming Guide › Locating Files Using Bookmarks](https://developer.apple.com/library/archive/documentation/FileManagement/Conceptual/FileSystemProgrammingGuide/AccessingFilesandDirectories/AccessingFilesandDirectories.html))

**Across devices: plan on no.** No Apple document promises that a bookmark resolves on another device, and several things point the other way:

- The Mac makes `.withSecurityScope` (app-scoped) bookmarks. "No sandboxed app other than the one that created the bookmark can obtain access" ([`bookmarkData` header doc](https://developer.apple.com/documentation/foundation/url/bookmarkdata(options:includingresourcevaluesforkeys:relativeto:))). iOS can't resolve with that option at all.
- Bookmarks encode volume and file identity. A [developer forum report](https://developer.apple.com/forums/tags/files-and-storage/?page=10) (secondary source) shows a bookmark failing to resolve on a second Mac, error 259.
- Paths differ. iCloud Drive lives under `~/Library/Mobile Documents/com~apple~CloudDocs/` on the Mac and `/private/var/mobile/Library/Mobile Documents/com~apple~CloudDocs/` on iOS. Third-party providers live under `…/Shared/AppGroup/<UUID>/File Provider Storage/`, and that UUID is specific to the device ([App Extension Programming Guide › File Provider](https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/FileProvider.html)).

The conclusion is an inference, not something Apple states: sync a portable locator and have each device make its own bookmark when the user grants access.

- **iCloud Drive:** the path relative to the `com~apple~CloudDocs` root is portable.
- **Third-party providers:** nothing portable exists, so the iPhone has to ask the user to pick the folder again.

## 3. Reading, writing and coordination

Apple's guidance for picked folders is explicit. In this order:

1. Call `startAccessing…`.
2. **Use a file coordinator for reads and writes.**
3. Call `stopAccessing…`.

The document picker page adds: "Always use file coordinators … to read and write to external documents" and "Always use a file presenter … when displaying the contents of an external document." ([Providing access to directories](https://developer.apple.com/documentation/uikit/providing-access-to-directories), [UIDocumentPickerViewController](https://developer.apple.com/documentation/uikit/uidocumentpickerviewcontroller))

Why it matters for providers like Working Copy:

- A coordinated read can create a placeholder or download from a remote server.
- `itemChangedAtURL:` reaches the provider "after the host app completes a coordinated write". Uncoordinated writes may never reach the provider's sync.

([App Extension Programming Guide › File Provider › File Coordination](https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/FileProvider.html))

**Doing it without blocking:**

- Use `coordinate(with:queue:byAccessor:)` with a background `OperationQueue`. Only access the files inside the accessor, using `intent.url`.
- For many files, give each its own coordinator so downloads run in parallel.
- Folder traversal can block, so keep it off the main thread.

([NSFileCoordinator.coordinate(with:queue:byAccessor:)](https://developer.apple.com/documentation/foundation/nsfilecoordinator/coordinate(with:queue:byaccessor:)), [Improving performance and stability when accessing the file system](https://developer.apple.com/documentation/foundation/improving-performance-and-stability-when-accessing-the-file-system))

**Coordination and suspension.** A granted coordinated read or write starts a background task. If the process is suspended while waiting, the request is cancelled with `NSUserCancelledError`. If the background task expires, the process is terminated. ([NSFileCoordinator § File Coordinators and iOS](https://developer.apple.com/documentation/foundation/nsfilecoordinator))

`UIDocument` does all of this: coordinated asynchronous reads and writes, extra background time, safe saving, and presenter add and remove around backgrounding. It is per-document, though, and doesn't help with folder enumeration or watching. ([UIDocument](https://developer.apple.com/documentation/uikit/uidocument))

## 4. Watching for changes

- **What you see.** An `NSFilePresenter` with `presentedItemURL` set to the folder gets `presentedSubitemDidChange(at:)`, `presentedSubitemDidAppear(at:)`, `presentedSubitem(at:didMoveTo:)` and `accommodatePresentedSubitemDeletion(at:completionHandler:)`. These fire for items anywhere under the folder. ([NSFilePresenter](https://developer.apple.com/documentation/foundation/nsfilepresenter), [presentedSubitemDidChange](https://developer.apple.com/documentation/foundation/nsfilepresenter/presentedsubitemdidchange(at:)))
- **What you don't see.** "Your presenter objects are not notified about changes made directly using low-level read and write calls to the file. Only changes that go through a file coordinator result in notifications." iOS has no FSEvents API at all, so this is the only watcher available. (`NSFilePresenter.h`)
- **Unreliable callbacks.** `presentedSubitemDidAppear` has a long history of not firing ([Stack Overflow, citing a DTS answer](https://stackoverflow.com/questions/12389726/nsfilepresenter-presentedsubitemdidappearaturl-method-never-gets-called)). Treat every callback as "something changed, rescan" rather than trusting the event type.
- **iCloud state changes.** `presentedItemDidChangeUbiquityAttributes(_:)` and `observedPresentedItemUbiquityAttributes` (iOS 11+) report changes such as download status. (`NSFilePresenter.h`)
- **Background rule (mandatory).** "If your app or extension enters the background with an active file presenter, it may be terminated by the system in order to prevent deadlock on that file." Call `removeFilePresenter(_:)` on `didEnterBackgroundNotification`, and `addFilePresenter(_:)` on `willEnterForegroundNotification`. ([NSFileCoordinator § File Presenters and iOS](https://developer.apple.com/documentation/foundation/nsfilecoordinator), [NSFilePresenter § File Presenters and iOS](https://developer.apple.com/documentation/foundation/nsfilepresenter))
- **Changes made while backgrounded.** Nothing replays them. The app must rescan the folder (and recheck the open file) when it returns to the foreground. This is my inference: Apple documents no queueing of presenter messages for removed presenters.
- **NSMetadataQuery.** It can watch `NSMetadataQueryAccessibleUbiquitousExternalDocumentsScope`, which covers documents outside the container that the app can access without user interaction. One community answer reports that adding the picked folder URL to `searchScopes` works for iCloud Drive. It only covers iCloud and is unverified on iOS 27. ([`NSMetadata.h`](https://developer.apple.com/documentation/foundation/nsmetadataquery), [Stack Overflow](https://stackoverflow.com/questions/53301879/enumerating-an-icloud-drive-directory))

## 5. iCloud items that aren't downloaded yet

- **Placeholders.** When you enumerate an iCloud Drive folder from a picked URL, files that aren't downloaded appear as hidden placeholders named `.<name>.<ext>.icloud`. Skipping hidden files drops them silently. `FileManager.displayName(atPath:)` gives the real name. (Reported in community threads: [1](https://stackoverflow.com/questions/61109063/get-the-names-of-files-in-an-icloud-drive-folder-that-havent-been-downloaded-ye), [2](https://stackoverflow.com/questions/53301879/enumerating-an-icloud-drive-directory). I haven't verified this on iOS 27 hardware, so it needs a device check.)
- **Download state.** `URLResourceValues.ubiquitousItemDownloadingStatus` is `.notDownloaded`, `.downloaded` (local copy is stale) or `.current`. `ubiquitousItemIsDownloading` and `ubiquitousItemDownloadingError` are also available. (`NSURL.h`, [ubiquitousItemDownloadingStatusKey](https://developer.apple.com/documentation/foundation/urlresourcekey/ubiquitousitemdownloadingstatuskey))
- **Triggering a download.** Either call `FileManager.startDownloadingUbiquitousItem(at:)`, which starts without waiting, or do a coordinated read, which waits until the download finishes. `NSFileCoordinator.ReadingOptions.immediatelyAvailableMetadataOnly` reads metadata without triggering a download. ([startDownloadingUbiquitousItem](https://developer.apple.com/documentation/foundation/filemanager/startdownloadingubiquitousitem(at:)), [immediatelyAvailableMetadataOnly](https://developer.apple.com/documentation/foundation/nsfilecoordinator/readingoptions/immediatelyavailablemetadataonly))
- **Third-party providers.** File Provider extensions use their own placeholders. A coordinated read makes the provider supply the file. Replicated providers (iOS 16+) keep "dataless" copies that the system downloads on access. ([File Provider](https://developer.apple.com/documentation/fileprovider), [Synchronizing the File Provider extension](https://developer.apple.com/documentation/fileprovider/synchronizing-the-file-provider-extension))
- **New in iOS 26: sync controls for an open file.** These all appear in `NSFileManager.h` in the 27.2 SDK:
  - `FileManager.pauseSyncForUbiquitousItem(at:)`: "Call this when opening an item to prevent sync from altering the contents".
  - `uploadLocalVersionOfUbiquitousItem(at:withConflictResolutionPolicy:)` with `.failOnConflict`.
  - `fetchLatestRemoteVersionOfItem(at:)`.
  - `resumeSyncForUbiquitousItem(at:with:)`.
  - `URLResourceKey.ubiquitousItemSupportedSyncControlsKey` says whether the provider supports these.

  A pause is **not** tied to the app's lifecycle: "sync doesn't automatically resume if the app closes or crashes". Pausing fails for plain folders; it applies to files only.

## 6. After suspension and relaunch

| | Suspended (still in memory) | Terminated, then relaunched |
| --- | --- | --- |
| Security scope | Kept. Scope belongs to the process. (Inference: no document says suspension revokes it.) | Lost. Resolve the bookmark, check `isStale`, then call `startAccessing…`. Can fail if the user revoked access. |
| File presenter | Must be removed on entering the background, or the app risks termination. Re-add on entering the foreground. | Recreate it after access is restored. |
| Changes made while away | Not delivered. Rescan when returning to the foreground. | Not delivered. Rescan at launch. |
| Coordinated I/O in progress | Gets an automatic background task. Waiting requests are cancelled when the app is suspended. | — |
| iCloud sync pause | Survives. | Survives. Resume it explicitly. |

## 7. What GrimoireCore already does, and what carries over

Files read: `Workspace/FolderBookmark.swift`, `Workspace/FolderWatcher.swift`, `Workspace/ProjectStore.swift`, `Workspace/ProjectLibrary.swift`, `Workspace/Workspace.swift` (open, release), `Workspace/OpenDocument.swift`, `Workspace/FileTree.swift`, `Workspace/PendingLifecycleOperation.swift` (`LifecycleIdentity`).

**Carries over as is**

- **`FolderBookmark`.** It already branches: `.withSecurityScope` on macOS, no options on iOS. That matches the SDK. Consider `.minimalBookmark` on iOS, since Apple's sample uses it, though it isn't required. Also consider `withoutImplicitStartAccessing` on resolve, so the explicit start and stop in `Workspace.open` stays balanced.
- **Holding access while a project is open.** `Workspace.open(_:)` starts access and `release(_:)` stops it. That fits iOS, where scope survives suspension, and the stale-bookmark refresh carries over too. Add handling for a scope the user revoked in Settings: `startAccessing` returns false, or a read fails with a permission error. The existing `.needsAccess` status and `regrantAccess` flow are the right place for it.
- **`ProjectStore` and `ProjectLibrary`.** Application Support works the same on iOS. A device-local `projects.json` holding device-local bookmarks is consistent with §2. Whatever syncs between devices (#141) must not be the bookmark bytes.
- **`ExternalChange.resolve`.** It's platform-neutral.

**Needs work for iOS**

- **`FolderWatcher` (iOS branch).** It already uses an `NSFilePresenter` with a serial queue. Two gaps:
  1. **It never removes the presenter on entering the background or adds it back on returning to the foreground.** Apple says this can get the app terminated. The watcher, or `Workspace`, needs scene-phase hooks plus a forced rescan on foreground.
  2. It only implements `presentedSubitemDidChange`, `didMoveTo` and `presentedItemDidChange`. Add `presentedSubitemDidAppear` and `accommodatePresentedSubitemDeletion`, and make the deletion one call its completion handler. Also consider `presentedItemDidChangeUbiquityAttributes` to refresh download badges. `OpenDocument` watches the file's parent folder with the same class, so the same fixes apply there.
- **Uncoordinated I/O.** Reads and writes are uncoordinated: `OpenDocument` uses `Data(contentsOf:)` and `Data.write(to:options: .atomic)`, `DocumentCreation` writes through a `FileHandle`, and `FileScanner` calls `contentsOfDirectory`. On the Mac this works because FSEvents sees raw writes. On iOS it means:
  - other apps' presenters, including Files and Working Copy, aren't told about Grimoire's saves;
  - File Provider extensions may not get `itemChanged`, so changes might not sync;
  - placeholders aren't materialised on read;
  - Grimoire's own watcher may miss changes that other apps make without coordination.

  Every file operation under a bound root needs to go through `NSFileCoordinator` on iOS. Doing it on the Mac too is harmless. This is the biggest piece of work this research turned up.
- **`FileScanner` and placeholders.** With `showsHiddenFiles` off, which is the default, `.foo.md.icloud` placeholders are skipped. Even with it on, the `.icloud` extension isn't a document extension. Pages that aren't downloaded would silently vanish from the sidebar on iPhone. The scanner needs to map placeholders back to their real names and carry a download state so the UI can show and fetch them. It also needs to run its traversal inside a coordinated read on a background queue.
- **`lastKnownPath` and `LifecycleIdentity` (device + inode).** On iOS the path contains container UUIDs that are specific to the device, and File Provider items may not keep a stable inode across eviction and re-download. I haven't verified this. Paths are fine as display hints, but anything that compares identities across launches (pending lifecycle operations) needs a test on iCloud Drive and on Working Copy before it's trusted on iOS.
- **`GitBaseline`.** It reads `.git` directly. Working Copy keeps `.git` out of the picked folder unless it knows the app welcomes it (Working Copy manual §6.4), so Git-based features may find no repository on iPhone.

## Open questions for device testing

1. Does iCloud Drive on iOS 27 still show `.icloud` placeholders inside a picked folder, or dataless files with real names (the replicated model)? This decides how much `FileScanner` has to change.
2. Do Working Copy edits (pull, checkout) reach Grimoire's presenter? That depends on Working Copy doing coordinated writes.
3. Are `LifecycleIdentity` inodes stable for iCloud Drive and Working Copy items across eviction and app relaunch?
4. Does `NSMetadataQuery` with a picked folder in `searchScopes` work on iOS 27 as a second watcher for iCloud?
