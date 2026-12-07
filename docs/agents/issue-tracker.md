# Issue tracker: GitHub

Issues and specs for this repo live in GitHub Issues at `xchrisbailey/grimoire.srcery`. Use the `gh` CLI for issue operations, run inside this clone so it picks up the repository from the Git remote.

## Conventions

- Create: `gh issue create --title "..." --body "..."`. Use `--body-file` for longer bodies.
- Read: `gh issue view <number> --json number,title,body,labels,comments`.
- List: `gh issue list --state open --json number,title,body,labels,comments`; add state and label filters as needed.
- Comment: `gh issue comment <number> --body "..."`
- Apply or remove a label: `gh issue edit <number> --add-label "..."` or `--remove-label "..."`
- Close: post the explanation with `gh issue comment`, then `gh issue close <number>`. On an already-closed issue, `gh issue close --comment` drops the comment and still exits 0.

## Sub-issues and blocking edges

`/to-tickets` and `/wayfinder` both use these. GitHub's native sub-issues and issue dependencies are the canonical form.

- Add a sub-issue: `gh issue create --parent <parent> ...`, or `gh issue edit <parent> --add-sub-issue <child>` afterwards.
- Add a blocker: `gh issue create --blocked-by <n>,<n> ...`, or `gh issue edit <child> --add-blocked-by <blocker>`. Publish blockers before the tickets they block, so each edge has a real issue to point at.
- Count open blockers: `gh api repos/xchrisbailey/grimoire.srcery/issues/<number> --jq .issue_dependencies_summary.blocked_by`. A ticket is unblocked when this is `0`. `gh issue view <n> --json blockedBy` also lists closed blockers, so don't count from it unfiltered.

## Pull requests as a triage surface

**PRs as a request surface: no.** _(Set to `yes` if this repo treats external PRs as feature requests; `/triage` reads this flag.)_

If changed to `yes`, triage external PRs through the same states and labels:

- Read: `gh pr view <number>`, `gh pr view <number> --comments` for the comments, and `gh pr diff <number>` for the diff.
- List external PRs: `gh api --paginate 'repos/{owner}/{repo}/pulls?state=open' --jq '.[] | select(.author_association | IN("OWNER","MEMBER","COLLABORATOR") | not) | {number, title, author: .user.login, labels: [.labels[].name]}'`
- Comment, label or close: `gh pr comment`, `gh pr edit --add-label`/`--remove-label`, `gh pr close`.

GitHub shares issue and PR numbers, so resolve an ambiguous `#<number>` with `gh pr view` before falling back to `gh issue view`.

## Skill instructions

When a skill says "publish to the issue tracker", create a GitHub issue. When it says "fetch the relevant ticket", read it as above.

A spec's single home is its file under `docs/specs/`. When a skill says to publish a spec, write the file, then create the issue with the Problem Statement, the Solution, and a link to the file. Tickets point at the file.

## Wayfinding operations

For `/wayfinder`, keep the map as one issue labeled `wayfinder:map` and create child tickets as sub-issues of it. Label children `wayfinder:research`, `wayfinder:prototype`, `wayfinder:grilling`, or `wayfinder:task`. Blockers work as in **Sub-issues and blocking edges**.

- Frontier: the map's open sub-issues with no assignee and no open blocker, in map order; the first wins.
  `gh api --paginate repos/xchrisbailey/grimoire.srcery/issues/<map>/sub_issues --jq '.[] | select(.state == "open" and (.assignees | length) == 0 and .issue_dependencies_summary.blocked_by == 0) | "#\(.number) \(.title)"'`
- Claim: `gh issue edit <number> --add-assignee @me`, as the session's first write.
- Resolve: comment with the answer, close the issue, then add a context pointer (gist and link) to the map's decisions.