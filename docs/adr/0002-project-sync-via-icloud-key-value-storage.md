# Sync projects and settings through iCloud key-value storage

The Mac and iPhone apps keep projects and settings in step through iCloud key-value storage (`NSUbiquitousKeyValueStore`), with one key per project and one per setting so edits to different projects on each device don't overwrite each other. Only shareable data syncs; folder bookmarks, paths and per-device state stay local because bookmarks can't be resolved on another device. Files themselves are never synced by Grimoire: they move through whatever provider holds the folder.

## Considered Options

- **CloudKit private database:** proper records and conflict handling, but a schema and more code for a few kilobytes of settings.
- **A settings file inside each project folder** (`.grimoire/project.json`): needs no entitlement and travels through any provider, including git, but writes into the user's folders and has no obvious home in a project with several folders.

## Consequences

- Both apps need the iCloud entitlement, so the Developer ID Mac build must embed a provisioning profile.
- Within one project, the last writer wins, except the project dictionary, which merges as a set.
