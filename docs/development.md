# Development

Grimoire is a native markdown editor for macOS with an iOS companion. It requires Xcode 27 with the macOS 27 and iOS 27 SDKs, XcodeGen, and SwiftLint. `README.md` covers the layout, opening the project, and packaging a release.

## Checks

`.github/workflows/ci.yml` runs on every PR and push to `main` using GitHub's **Xcode 27.1** runner: all four package test suites (non-model tests for `GrimoireIntelligence`), release parse-speed tests on `main`, `Build GrimoireMac`, `Build GrimoireiOS`, `swift-format`, `swiftlint`, `package-strings`, and `dmg-layout`. Because CI and `release.yml` build on **Xcode 27.1**, avoid adopting Xcode 27.2-only SDK APIs (such as `ToolbarItem.hidden(_:)`) even when a local Mac has Xcode 27.2 installed.

CI does **not** run two checks that still require a local Mac:

- `test-ios` (`GrimoireiOSTests` on the iPhone Duo simulator)
- On-device Apple Intelligence evaluations (`WritingEvaluations` / `modelIsReady` suites in `GrimoireIntelligence`)

Run `scripts/check.sh` (or targeted `scripts/check.sh --only test-ios,test-intelligence`) from the root of the checkout or worktree to cover those locally, or run a full `scripts/check.sh` at a clean head before a release when using the optional `pre-push` hook (`scripts/install-hooks.sh`). `scripts/check.sh --help` lists all steps and options. Results land in `build/check-logs/<sha>/summary.txt` with per-step logs beside it.

The suites in `GrimoireIntelligence` gated on `modelIsReady` run the real on-device model, so they only run on a Mac that has it, and its output varies from run to run. `WritingEvaluations` fails now and then on unchanged code. When a failure sits only in those suites, the script reruns the package once; a pass on the rerun counts, and the summary shows both result lines and the name of the test that failed. Any other failure is real until it has a ticket or a measured cause, and a failure that repeats is real regardless. Never call a non-model failure a flake without one of those.

Derived data (`build/DerivedData`) and each package's `.build` sit inside the checkout, so runs in separate worktrees don't share a build; the app builds' package checkouts are shared through `grimoire-source-packages` in the git common directory. The first check in a fresh worktree takes about two minutes, and the very first one on a machine needs a network connection to fetch the packages.

The timing tests assume a local Apple silicon Mac. On a slower machine, set `GRIMOIRE_PERF_BUDGET_SCALE` to stretch their budgets.

`WKWebView` never loads inside `swift test`, so PDF export and print can't be covered there. Check them in the built Mac app.

Native QA notes for folder content templates are in [docs/qa/folder-content-templates.md](qa/folder-content-templates.md).

## Workflows

- `ci.yml` runs package tests, Mac/iOS builds, and lint on PRs and `main` (Xcode 27.1).
- `release.yml` packages and notarizes the Mac DMG, deploys the Sparkle feed, and (when `SHIP_IOS=true`) uploads `GrimoireiOS` to TestFlight when a `v*` tag is pushed; see `docs/RELEASING.md`.
- `pages.yml` deploys `site/` with the newest release's `appcast.xml` when `site/`, `scripts/assemble-pages.sh` or the workflow changes on `main`.
