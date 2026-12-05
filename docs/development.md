# Development

Grimoire is a native markdown editor for macOS with an iOS companion. It requires Xcode 27 with the macOS 27 and iOS 27 SDKs, XcodeGen, and SwiftLint. `README.md` covers the layout, opening the project, and packaging a release.

## Checks

Checks run locally; no workflow runs them.

Run `scripts/check.sh` from the root of the checkout or worktree, at a clean tree, before a branch is reviewed or merged. `scripts/check.sh --help` lists its steps and options. It takes a long time, so run it in the foreground with a long timeout. Read the result in `build/check-logs/<sha>/summary.txt`, which the script also prints; full per-step logs sit beside it. The `pre-push` hook (`scripts/install-hooks.sh`, once per clone) refuses `main` and `v*` tags for a commit without a recorded pass.

The suites in `GrimoireIntelligence` gated on `modelIsReady` run the real on-device model, so they only run on a Mac that has it, and its output varies from run to run. `WritingEvaluations` fails now and then on unchanged code. When a failure sits only in those suites, the script reruns the package once; a pass on the rerun counts, and the summary shows both result lines and the name of the test that failed. Any other failure is real until it has a ticket or a measured cause, and a failure that repeats is real regardless. Never call a non-model failure a flake without one of those.

Derived data (`build/DerivedData`) and each package's `.build` sit inside the checkout, so runs in separate worktrees don't share a build; the app builds' package checkouts are shared through `grimoire-source-packages` in the git common directory. The first check in a fresh worktree takes about two minutes, and the very first one on a machine needs a network connection to fetch the packages.

The timing tests assume a local Apple silicon Mac. On a slower machine, set `GRIMOIRE_PERF_BUDGET_SCALE` to stretch their budgets.

`WKWebView` never loads inside `swift test`, so PDF export and print can't be covered there. Check them in the built Mac app.

Native QA notes for folder content templates are in [docs/qa/folder-content-templates.md](qa/folder-content-templates.md).

## Workflows

- `release.yml` packages a DMG when a `v*` tag is pushed; see `docs/RELEASING.md`.
- `pages.yml` deploys `site/` with the newest release's `appcast.xml` when `site/`, `scripts/assemble-pages.sh` or the workflow changes on `main`.
