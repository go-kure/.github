# go-kure .github Agent Instructions

This document provides guidance for agents working on this repository.

## Project Overview

This is the `go-kure/.github` repository — the org-level governance hub for the go-kure GitHub
organization. It provides:

- **Org settings management**: Repository rules, labels, and merge policies for all go-kure repos
- **Reusable workflows**: Shared CI/CD workflows consumed by kure and launcher
- **Community files**: CONTRIBUTING, CODE_OF_CONDUCT, SECURITY, PR template (org-wide defaults)
- **Design documents**: Architecture and design decisions for the go-kure org
- **Standards reference**: How go-kure repos are configured and why

**Documentation sync is mandatory** across all go-kure repos — code and
documentation change in the same PR. This repo hosts the canon
([`docs/standards.md`](docs/standards.md) → "Documentation Sync") and the canonical
`scripts/check-doc-sync.sh`. As a docs-only repo, keep `docs/standards.md`, the
labels reference, and design docs in sync when you change them.

## Local Development

`mise tasks` lists every local check, test, and script wrapper (lint, doc-sync, action-pins,
settings audit/apply, ...); `mise run <task>` runs one, `mise run verify` runs everything CI runs.
`scripts/check-mise-ci-parity.sh` (`mise run check:mise-ci-parity`, also in CI) keeps that true for the
script lists. A `.sh` file that `lint:shell` shellchecks, or a `scripts/test/*-test.sh` suite that
`test` runs, must appear in `ci.yml` too, and the reverse. Adding a script means adding it to both,
or the check fails. It reads one form per list and refuses anything else: a line starting with
`shellcheck` followed by plain flags and paths, and a suite run as `bash scripts/test/<name>-test.sh .`
on a line of its own. Other test runners, such as the renovate lane's node script, are not compared.

`mise run verify` needs git-cliff for `scripts/test/release-test.sh`, and `mise run test` installs it
first (`tools:git-cliff`, through `scripts/release/install-git-cliff.sh`, into `.tools/bin` in the
checkout, so no `sudo`). The version is `GIT_CLIFF_VERSION` under `[env]` in `mise.toml`, not under
`[tools]`: mise would install git-cliff from its own backend and skip the installer's signature check.
With no version argument the installer reads that line from the `mise.toml` two directories above
itself, so `ci.yml`, `release.yml` and `release-publish.yml` name no version at all.
`check-mise-ci-parity.sh` fails when any of the three sets `CLIFF_VERSION` or `GIT_CLIFF_VERSION`,
and Renovate bumps only the `mise.toml` line (`scripts/test/renovate-git-cliff-pins-test.mjs`). The
release workflows find `mise.toml` because their sparse checkout of `scripts/release` runs in cone
mode, which also checks out the root files; `scripts/test/release-checkout-pin-test.sh` makes that
checkout and fails if the pin stops arriving with it. A version argument still wins over the file.
The installer never waits for a `sudo` password: it
uses `sudo -n` and exits before downloading when that would ask. It creates a missing install
directory first, and it does nothing when the `git-cliff` in that directory already prints exactly the
wanted version (a binary elsewhere on `PATH` never counts, because its origin is unknown). In an
unattended run, set
`GIT_CLIFF_INSTALL_DIR` to a writable directory instead of installing into `/usr/local/bin`.

## Repository Structure

```
.github/
├── governance/
│   ├── repository-settings-policy.yaml  # Machine-readable settings policy
│   └── repository-settings-policy.schema.json  # Its closed schema (checked before any audit/apply)
├── standards/
│   ├── github-workflows.md              # Shared-workflow guide (vendored into kure/launcher docs)
│   ├── labels.json                      # Standard issue labels
│   ├── labels.schema.json               # Its closed schema (github-settings.sh, check-label-docs.sh)
│   ├── labels.md                        # Label naming conventions
│   └── release-process.md               # The release guide (vendored into kure/launcher docs)
├── scripts/
│   ├── github-settings.sh               # Settings audit/apply script
│   ├── check-doc-sync.sh                # Doc-sync Layer 2 (structure) — canonical
│   ├── check-doc-gate.sh                # Doc-sync Layer 3 (change-gate) — canonical
│   ├── check-links.sh                   # Doc-sync Layer 1 (link check) — canonical
│   ├── check-forbidden-terms.sh         # No Downstream References guard — canonical
│   ├── check-workflow-refs.sh           # Guards AGENTS.md and both workflow docs against dead workflow refs
│   ├── check-mise-ci-parity.sh          # Guards mise.toml and ci.yml checking the same scripts
│   ├── exact-array-member.sh            # Shared helper (check-doc-sync.sh, github-settings.sh)
│   ├── pr-review-fail-closed-digest.sh  # Org-wide digest of fail-closed pr-review-threads runs
│   ├── release-state.sh                 # What a tag's publish run actually did (read-only; release-state.yml)
│   ├── release/release.sh               # The release script release.yml runs in every caller — canonical
│   ├── release/publish-policy.sh        # Publish's per-line progression and Latest decisions
│   ├── release/check-release-notes.sh   # Publish refuses notes GoReleaser would drop (changelog.disable, empty file)
│   ├── release/deploy-docs-push.sh      # The docs deploy's write and push (deploy-docs-push action)
│   ├── lib/json-schema.sh               # Draft-07 subset validator in jq (both schemas above)
│   └── lib/api.sh                       # Shared HTTP API utilities
├── .github/
│   ├── workflows/                       # GitHub Actions — self-CI, org settings, and the
│   │                                     # reusable/caller workflows; see "Available reusable
│   │                                     # workflows" below for the full list, don't duplicate it here
│   └── actions/                         # Composite actions — see "Composite Actions" below
├── ISSUE_TEMPLATE/
│   ├── bug.yml
│   └── feature.yml
├── profile/
│   └── README.md                        # Org overview page
├── docs/
│   ├── standards.md                     # go-kure org standards (canonical)
│   └── design/                          # Design documents
│       ├── README.md                    # Index
│       ├── oci-layout.md
│       ├── api-stability.md
│       ├── package-structure.md
│       └── oam-runtime.md
├── docs-map.yaml                        # This repo's own doc-sync map (repo_type: docs-only)
├── CODE_OF_CONDUCT.md                   # Org-wide default
├── CONTRIBUTING.md                      # Org-wide default
├── SECURITY.md                          # Org-wide default
└── PULL_REQUEST_TEMPLATE.md             # Org-wide default
```

## Working with Repository Settings

Settings are defined in `governance/repository-settings-policy.yaml` and applied via
`scripts/github-settings.sh`. The script governs: top-level repo settings (merge methods,
wiki/issues/discussions/projects toggles, commit-title/message formats — see `SETTING_KEYS`
in the script), the `secret_scanning` / `secret_scanning_push_protection` /
`dependabot_security_updates` / `private_vulnerability_reporting` / `code_scanning` security keys
(the last two each read from their own endpoint, not the repository GET; a `github_repos`
override can set any of the five to `unmanaged`, for a setting the repository is not offered), opt-in per-repo Actions permissions (an optional
`actions:` block: `sha_pinning_required`, `default_workflow_permissions`,
`can_approve_pull_request_reviews`, `approval_policy` — `REPO_ACTIONS_*_KEYS` in the script; a
repo with no key declared is never read or written; the policy sets `approval_policy` per repo), labels (`standards/labels.json`), and branch
rulesets (rule types are a registry in the script — `RULE_TYPE_ORDER`/`RULE_KIND` — not a
hardcoded list; adding a new rule type means adding a registry entry). See `docs/standards.md`
§ "Repository Settings" for the full governed key list, and that same script's plan file
history for what's deliberately still out of scope (environments, webhooks, per-repo allowed
actions lists and runner groups, collaborators, ...).

### Auditing settings

```bash
# Audit all repos (CI mode, JSON output)
./scripts/github-settings.sh --all --ci --json

# Audit a specific repo
./scripts/github-settings.sh kure --ci
```

Or via mise, which forwards every argument after `--` (`mise run settings -- --all --ci --json`).

The `settings.yml` workflow runs this automatically in audit mode on push to main (when
`governance/` or `standards/` files change) and daily at 06:00 UTC. The two triggers fail on
different things:

- **Push** runs `--report-only`: a preview that lists the drift, with a warning, and
  exit 0. The pushed policy change is exactly what nothing has applied yet, so failing on it
  would make every policy merge red.
- **Schedule** runs `--warn-label-drift`: it fails on any drift except label colour/description
  drift, which warns. An `EXTRA` label (one created live, not yet in `labels.json`) still fails.
- A manual audit (`workflow_dispatch`, `mode: audit`) passes neither flag and fails on any drift.

### Applying settings changes

1. Edit `governance/repository-settings-policy.yaml`. A key the script does not model is
   refused by its schema, `governance/repository-settings-policy.schema.json`: a new setting,
   rule type or rule parameter goes into the schema (and the script's registry) in the same
   change. A rule's parameters that the rulesets API requires (`RULE_REQUIRED_PARAMS`) may sit in
   either layer: they are checked on the merged rule each repo receives (`github_defaults`
   deep-merged with its `github_repos` override), and a missing one fails validation before any
   audit or apply, naming the repo, ruleset, rule and parameter.
2. Run `./scripts/github-settings.sh --all` locally to preview changes (or `mise run settings -- --all`)
3. Commit and open a PR
4. After merge, trigger `settings.yml` manually via `workflow_dispatch` with `mode: apply`
   (`repo` defaults to `all`)

`--apply` deletes a label the labels file does not declare only when no issue and no pull
request carries it; Discussions are not counted (`docs/standards.md` § "Extra labels").

Exit status: audit mode exits 1 when it finds any drift (`--warn-label-drift` leaves label
colour/description drift out of that; `--report-only` exits 0 and warns instead). `--apply`
exits 1 when any write it
attempted failed — a ruleset create/update, the classic-protection delete, a label
create/rename/update/delete, or a repository, security, Actions permissions or organization
settings write — or kept classic branch protection that a policy ruleset should replace because
no live ruleset does yet, or could not read (or encode) a repo's default branch, or could not
read a repo Actions permissions endpoint the policy manages (audit mode counts both as drift too), and
lists each failed write in the summary. The run continues past a failed write, so one refusal
does not hide the rest. Drift that `--apply` cannot fix (a label `DUPLICATE`, an audit-only
`BLOCKED` setting) is reported but does not fail an apply run; audit mode is the gate for that.
Classic protection kept with a `SKIP` because no policy ruleset targets the branch is neither
drift nor a failure, in either mode.

### Finding drift from live settings (`--import`)

```bash
# Print only what a repo's live settings/rulesets diverge from policy, as
# policy-shaped YAML ready to paste under github_defaults or github_repos.<repo>
./scripts/github-settings.sh kure --import

# Same, for every repo — read-only, never writes governance/*.yaml itself
./scripts/github-settings.sh --all --import
```

`--import` covers repo settings, the five security keys, the Actions permissions keys the policy
manages for the repo, and rulesets only — it never touches
labels, since those are governed by `standards/labels.json`, not
`governance/repository-settings-policy.yaml`. Label drift is reported by audit mode (running
the script without `--import`) instead. An Actions key no policy tier declares is not read, so
`--import` cannot bootstrap an `actions:` block from nothing: declare one, and `--import` then
prints the live value of each key that differs from it. An Actions endpoint it cannot read is
flagged with a `could not read actions/...` warning on stderr.

A repo with nothing to fold in prints
`# <repo>: settings/security/actions/rulesets match policy — nothing to import`; any failed read
(the repository settings, the rulesets list, a single ruleset, or an Actions endpoint) suppresses
that line and makes `--import` exit 1 (with `--all`, after every repo has been printed), so a
partial import is never reported as a complete one. A repo whose settings cannot be read prints
nothing else. A live
ruleset rule type the script doesn't model yet (not in the `RULE_KIND` registry) is omitted
from the printed YAML and flagged with an `unmapped_rule_types` warning on stderr instead of
being silently dropped. A live ruleset with no rules imports with its enforcement, target,
conditions and bypass actors, every flag rule `false` and no parameterized rule. A
`github_repos` override can set a flag rule `false` but cannot remove a parameterized rule that
`github_defaults` declares (the two are deep-merged), so a live ruleset lacking one is left out
of the YAML with an `override cannot remove` warning on stderr, and `--import` exits 1. The same
applies to a live ruleset that `github_defaults` declares with a `repos:` scope excluding the
repo: a `github_repos` entry of that name is ignored there, so it is omitted with an
`omitted from import` warning naming the scope. A
policy-applicable ruleset that no longer exists on the repo (deleted
on GitHub) is flagged with a `# WARNING: policy ruleset(s) expected ... not found live
(deleted?)` comment instead of reading as a clean match; if the live-rulesets list or any single
ruleset cannot be read (permissions, rate limit, transient error), that check is skipped rather
than reporting rulesets as deleted, and a `could not fetch live rulesets` warning is printed
instead.

A ruleset can also be declared **repo-only**, under `github_repos.<repo>.rulesets` with no
matching `github_defaults.rulesets` entry — the normal target for pasting an `--import` dump of
an unmanaged live ruleset that shouldn't become an org-wide default. It applies only to the
repo(s) that declare it.

### Environment variables

`GITHUB_ORG` (default `go-kure`) and `GITHUB_REPOS` (default `$GITHUB_REPOS_DEFAULT`, itself
defaulting to `.github kure launcher go-kure.github.io`, space-separated) override which
org/repos every mode above targets — useful for testing against a fork or a subset of repos.
`--all --apply` mutates every repo in this list, including `go-kure.github.io`.
`GITHUB_REPOS_DEFAULT`, `LABELS_FILE` and `POLICY_FILE` exist for a thin consumer org that runs
this script from its own repo against its own policy and label files (`docs/standards.md`,
"Repository Settings"). Scope validation checks `repos:` entries against `GITHUB_REPOS_DEFAULT`
unioned with `GITHUB_REPOS`, so a consumer sets both, not just `GITHUB_REPOS`.

### Adding or changing labels

Edit `standards/labels.json`. See `standards/labels.md` for naming conventions and the category reference before adding new labels. The settings script syncs labels to all repos automatically — this includes color/description metadata drift on a label that already exists live: `--apply` rewrites a live label's color or description to match `labels.json`, not just creating and renaming labels.

`scripts/check-label-docs.sh` (`mise run check:label-docs`) guards `standards/labels.md` against
drifting from `standards/labels.json` in both directions — add a label to one and forget the
other, and CI fails. `area/` is an open per-repo namespace: a repo may create `area/<component>`
directly, but it must be back-filled into **both** `labels.json` and the `area/` row in
`labels.md`'s Category Reference table in the same unit of work, or CI (settings audit for
`labels.json`; `check-label-docs.sh` for `labels.md`) reports it `EXTRA` or a drift `FAIL`. Scope
a repo-specific value with `repos` in `labels.json` (see `docs-skip`, `area/oam` for examples) so
the settings audit doesn't require it org-wide.

## Working with Organization Settings

Distinct from repository settings above: this governs `orgs/go-kure` itself (member
privileges, new-repo security defaults, org-wide Actions permissions) via a `github_org:`
block in the same `governance/repository-settings-policy.yaml`, with no per-repo override
tier. Reached only through `--org` — every other invocation of
`scripts/github-settings.sh` (`--all`, a single repo, the daily `settings` job in
`settings.yml`) never touches this and never needs the scope below.

**Prerequisite**: `--org` requires a token with the `admin:org` scope
(`gh auth refresh -h github.com -s admin:org` locally; `secrets.SETTINGS_PAT` for the
`settings-org` job in `settings.yml`, unverified as of when this was added — check
https://github.com/settings/tokens and rotate if it doesn't have it). Without the scope,
`--org` fails fast with a named error instead of a bare 403.

```bash
# Audit organization-level settings
./scripts/github-settings.sh --org --ci

# Apply organization-level settings
./scripts/github-settings.sh --org --apply

# Print live org settings that drift from policy, as paste-ready github_org: YAML
./scripts/github-settings.sh --org --import
```

Or via mise: `mise run settings -- --org --ci` / `--org --apply` / `--org --import`.

Some fields are readable but not writable via `PATCH /orgs/{org}` (`ORG_READONLY_KEYS` in
the script — e.g. `two_factor_requirement_enabled`, set via the org/enterprise UI).
`--org --apply` audits them normally but reports `BLOCKED` instead of attempting a PATCH
that would error.

**Organization-level rulesets are not modeled.** `GET /orgs/go-kure/rulesets` returns HTTP
403 "Upgrade to GitHub Team to enable this feature" — a billing-tier limit, not a token
scope. If the org ever upgrades, the existing rule registry
(`RULE_TYPE_ORDER`/`RULE_KIND`) and `ruleset_diff` engine that already drive repo-level
rulesets are the natural starting point — org rulesets use the identical `rules` array
vocabulary, they'd just need a new endpoint and `repository_name`/`repository_property`
condition support.

## Working with Design Docs

Design docs live in `docs/design/`. Each doc tracks its own version and changelog inline.

### Adding a new design doc

1. Create `docs/design/<topic>.md` using this format:

```markdown
# [Title]

> **Version** 1.0 · **Updated** YYYY-MM-DD

## Changelog

| Version | Date | Summary |
|---------|------|---------|
| 1.0 | YYYY-MM-DD | Initial document |

---

[content]
```

2. Add a row to `docs/design/README.md`

### Updating an existing doc

1. Make the change
2. Bump the version number (patch for corrections, minor for new content)
3. Add a row to the changelog table
4. Update the version in `docs/design/README.md`

## Working with Community Files

`CODE_OF_CONDUCT.md`, `CONTRIBUTING.md`, `SECURITY.md`, and `PULL_REQUEST_TEMPLATE.md` are
**org-wide defaults** — GitHub applies them to any go-kure repo that does not have its own copy.

Changes here propagate to all repos automatically. Review carefully.

## Working with Reusable Workflows

Reusable workflows have `on: workflow_call` in their trigger. Caller workflows (ending in
`-caller.yml`) are the thin wrappers that live in each consumer repo and delegate to these.

### Available reusable workflows (`on: workflow_call`)

| Workflow | Consumer trigger | Purpose | Key inputs | Secrets needed |
|----------|-----------------|---------|------------|----------------|
| `auto-rebase.yml` | push to `main`, and a PR labelled `auto-rebase` (via `auto-rebase-caller.yml`) | Rebases only the open PRs labelled `auto-rebase`, when main is updated or when the label is added. Add it to the PR that is about to merge: `gh pr edit <n> --add-label auto-rebase` | — | `AUTO_REBASE_PAT` |
| `claude.yml` | issue and issue-comment events containing `@claude` (via `claude-caller.yml`); no `pull_request` trigger — a PR event carries no mention, so the job would only start and skip — and no review trigger, because Copilot's review events leave a run held as `action_required` (see `standards/github-workflows.md`) | @claude AI assistant on PRs and issues | — | `CLAUDE_CODE_OAUTH_TOKEN` |
| `pr-review.yml` | PR open/sync/reopen, drafts included (via `pr-review-caller.yml`; `ready_for_review` dropped once the rollout window closed — see `docs/pr-review-threads.md` § Draft PRs) | 2-pass AI code review via the `pr-review-threads` composite action; one resolvable, merge-gating PR review thread per finding (deduped by fingerprint, auto-resolved when fixed or judged a false positive). `pr-review.yml`'s own default `PR_REVIEW_THREADS_MODE` is now `enforce` (go-kure/.github#108), matching the org variable's live value since 2026-08-18. `pr-review / AI Code Review` is a required status check on kure/launcher only, deliberately excluded from `.github` — see `governance/repository-settings-policy.yaml` and `docs/standards.md` § Same-repo composite actions and the pin-bump procedure | `pr_review_context` (string, optional); `bot-login` (string, default `''` — the login `BOT_PAT` posts as, REST spelling; required with `BOT_PAT`, refused without it); `standards-file` (string, default `docs/standards.md` — a path in the checkout `standards-source` names, `''` disables PROJECT STANDARDS); `standards-source` (string, default `action` — this repo at the pinned SHA; `caller` reads `standards-file` from the calling repo's checkout) | `BOT_PAT` (optional — a caller's own user-account PAT, used ahead of `KURE_BOT_PAT`; needs `bot-login`); `KURE_BOT_PAT` (optional — falls back to `github.token`, which can create but never resolve its own threads; see "Token and bot identity" in `docs/pr-review-threads.md`) |
| `release.yml` | `workflow_dispatch` from `main` or `release/vX.Y` (via the caller's `release.yml`, which offers `action` as a choice list) | The one manual release workflow: branch/action guard → CI wait (real `release*` runs only) → `scripts/release/release.sh` at this workflow's own commit (tag, CHANGELOG section, VERSION bump, and on `start-next-*` the old line's `release/vX.Y` branch, in one atomic push) → wait for Publish. Guide: `standards/release-process.md` | `action` (string, default `release`), `dry_run` | `KURE_BOT_APP_ID`, `KURE_BOT_APP_PRIVATE_KEY` |
| `release-publish.yml` | version tags (`v*`), and `workflow_dispatch` against an existing tag to re-publish it, via the `release-publish.yml` caller | GoReleaser (which artifacts, if any, is the consumer's `.goreleaser.yml` — a library repo may produce none), docs deploy, Go proxy refresh | `go_module` (required, e.g. `github.com/go-kure/kure`) | none (uses `secrets.GITHUB_TOKEN`) |
| `release-state.yml` | `workflow_dispatch` with a tag, via the caller's `release-state.yml` (permissions `contents: read`, `actions: read`; sets `run-name: Release state ${{ inputs.tag }}`) | Read-only: runs `scripts/release-state.sh` at this workflow's own commit for the calling repository and the tag, under the caller's token, and writes the state and its evidence to the job summary. An undetermined state fails the run. Guide: `standards/release-process.md` § Determining what a release actually did | `tag` (required) | none (uses `github.token`) |

Consumer repos call these as:
```yaml
uses: go-kure/.github/.github/workflows/<name>.yml@main
secrets: inherit
```

`ci.yml`, `renovate-cache-seed.yml`, `settings.yml`, `pr-ci-health.yml`, `pr-review-digest.yml`,
`pr-review-runner-boundary-probe.yml` and `pr-review-threads-namespace.yml` are **not** reusable —
`ci.yml` is this repo's own self-CI (`pull_request` + `workflow_dispatch`),
`renovate-cache-seed.yml` saves, on the default branch, the Renovate install cache that the `test`
job of `ci.yml` restores (push of the pin or of the workflow, daily schedule and
`workflow_dispatch`; see `docs/standards.md`), `settings.yml` is this
repo's own org-settings audit/apply (push to `governance`/`standards`, daily schedule and
`workflow_dispatch`; see above), and `pr-ci-health.yml` is an unrelated org-wide open-PR CI-health
check (daily schedule and `workflow_dispatch`; see `docs/standards.md` § "PR CI Health"). The last
two used to share one workflow, so a red run of either looked like one problem; they are separate
so the Org Settings status means settings only. `pr-review-digest.yml` is this repo's own daily
org-wide scan for fail-closed `pr-review-threads` events (schedule + `workflow_dispatch`; see
`docs/pr-review-threads.md` § Fail-closed alerting). `pr-review-runner-boundary-probe.yml` is a
manual acceptance run (`workflow_dispatch` only) of the runner's process boundary on the review
pool and records the bundle record of the image it ran in (bundle only, not the base layer); see
`docs/pr-review-threads.md` § Process boundary. `review-pool-acceptance.yml` is the
second run on that pool: a hand dispatch, and also callable by another workflow (`workflow_call`,
see below); no workflow calls it yet. `pr-review-threads-namespace.yml` is this repo's own
per-pull-request lane for the `pr-review-threads` suite on the review pool, with the namespace cases
required (`pull_request` on the code under test, same-repository pull requests only, not a required
check); see `docs/pr-review-threads.md` § Process boundary. None of the seven is consumed by
kure/launcher.

`review-pool-acceptance.yml` is the only workflow in the org that calls a real review backend on
the review pool: it completes one `review-run` review of a commit range in this repository and
records what ran. A caller passes `secrets: inherit` and the same four inputs as a dispatch. In a
call the concurrency group carries the calling run's id, so pull requests do not queue behind each
other, while a hand dispatch keeps the repository-wide group. The group reads `github.workflow_ref`
and never `github.event_name`, which in a call is the caller's event. The artifact is named with the run
id and the run attempt, so a rerun does not collide with its first attempt, and the name is the
`artifact` output of the call. `scripts/test/review-pool-callable-test.sh` pins all three. It is separate from the boundary probe on purpose, because the probe holds no
secret and calls no model, and this one holds the backend credential. Five limits decide its shape,
and a reader needs all five before dispatching it. The pool image installs no bubblewrap, so the
review passes `--sandbox none` and the job's own container is the boundary. Because that review
reads its checkout with the credential in its environment, the job reviews only commits this
repository itself carries: the resolve step refuses a revision or a base that is reachable from
neither `refs/remotes/origin/` nor `refs/tags/`, the two namespaces the checkout fills from this
repository's own branches and tags. A fork pull request's head is outside both, because the checkout
fetches it into `refs/remotes/pull/`, so a test over every remote-tracking ref would admit it. An
empty trusted set is refused first and separately, so a fetch that created no trusted ref cannot
read as nothing to object to. The image bakes no
backend credential, so the job checks the credential the chosen backend needs and refuses by name
instead of launching a review that cannot authenticate. The runner renames no credential: it hands
its own environment to the backend binary, so the variable that matters is the one that binary reads
for itself. `claude` needs `CLAUDE_CODE_OAUTH_TOKEN`, `codex` needs `OPENAI_API_KEY`, and
`opencode:<provider>/<model>` needs the named provider's key. This organization holds the first two,
so an `opencode:anthropic/...` dispatch refuses at that step until someone provisions
`ANTHROPIC_API_KEY`, and a provider the organization holds no key for refuses for that reason rather
than as an unknown backend.
The pool pods run with `hostUsers: false`, so the job records `user.max_user_namespaces` read
inside the pod. A pod cannot read its own image digest, so the job records the deterministic record
of `/opt/review-runner` taken by the image's own `review-bundle-verify`. That bundle record is the
only identity the record carries. A registry read for the digest of the `latest` tag was dropped,
because the package is private and the anonymous token read was refused on every run.
Every run uploads `review.md`, `provider.json`, `findings.json` and its own `acceptance.json` as
one artifact, and the run fails unless the review completed and all three files exist.

### When updating a reusable workflow

- Changes take effect for **all consumer repos immediately** after merge to `main`
- Test by triggering the corresponding `-caller.yml` workflow manually before merging (or, for the
  release workflows, by running the workflow itself via `workflow_dispatch` with `dry_run: true`)
- `release.yml` accepts `dry_run: true` for a preview run; a dry run is allowed from any branch
  and changes nothing. `release-publish.yml` has no `dry_run` input — it
  triggers on the version tag itself, so test changes to it via a caller repo's tag on a fork or a
  scratch tag first.
- `release.yml` and `release-publish.yml`'s `validate` job check out `scripts/release/` from
  `job.workflow_repository` at `job.workflow_sha` — this workflow's own commit, not the caller's and
  not `main` — so a workflow and the script it runs always change together. A guard step refuses an
  empty value first, because `actions/checkout` would silently take the default branch.
  actionlint 1.7.12 does not know these two `job` properties yet; `.github/actionlint.yaml` ignores
  exactly that message in these two files and in `release-state.yml`, which checks out
  `release-state.sh` the same way. `scripts/test/release-test.sh` tests both scripts
  against real git repositories with the git-cliff version the workflows pin.
- `release-publish.yml`'s `validate` job checks **version progression within the tag's own line**
  (`publish-policy.sh progression`): the tag must be greater, in semver order, than every other
  `vX.Y.*` tag, so a backport `v0.2.1` passes beside `v0.3.0-alpha.4`, and `v0.2.0` passes after
  `v0.2.0-rc.1` (which `sort -V` orders the other way). The check is **skipped on
  `workflow_dispatch`**: progression is a property of creating a tag, and a dispatch re-publishes a
  tag that already passed it. A full re-run of a tag-push run does re-check it, so once a newer tag
  of the same line exists, re-publish through dispatch instead. Tag-format and CHANGELOG validation
  still run on every path; the format check is what rejects a branch ref.
- `validate` also decides **which release is Latest** (`publish-policy.sh latest`): `true` only for
  the highest stable tag. `goreleaser` passes it as `MAKE_LATEST` (callers' `.goreleaser.yml` set
  `make_latest: "{{ .Env.MAKE_LATEST }}"`) and `deploy-docs` as `set_latest`, so a backport or an
  older re-published tag moves neither GitHub's Latest release nor the docs site's `latest`. Both
  refuse an empty value rather than guess.
- `goreleaser` also **refuses notes that GoReleaser would drop** (`scripts/release/check-release-notes.sh`,
  a step between "Extract release notes" and "Run GoReleaser"). GoReleaser reads `--release-notes` only
  in its changelog step and skips that step when the caller's `.goreleaser.yml` sets
  `changelog.disable: true`, so every step succeeds and the release body is a single newline. A caller
  therefore must not set `changelog.disable` (git-cliff, not GoReleaser, writes the notes; with
  `--release-notes` set GoReleaser generates no changelog of its own). The step fails the run, naming
  the setting, when the config's `changelog` block mentions `disable` in any way other than the exact
  line `disable: false` (it decodes no YAML, so a template, an escape, a value on the next line or any
  other spelling is refused, whatever GoReleaser would make of it), or when `release-notes.md` is
  missing or holds only whitespace. It is a best-effort line-by-line guard: it reads the config's
  `changelog` block and nothing else, and does not read flow-style documents, aliases or merge keys. It runs before GoReleaser
  creates anything on GitHub. It reads two files and cannot prove that GitHub shows the body; the
  first real release after a caller drops the setting is that proof.
  `scripts/test/release-notes-contract-test.sh` tests it.
- `release-publish.yml`'s `goreleaser` job **refuses to publish over a tag that already has a
  release**, as its first step, before checkout. The probe lives in the publishing job rather than
  a job of its own because `gh run rerun --failed` reschedules the failed `goreleaser` job but
  carries a separate job that succeeded over without running it — which is how a caller-side guard
  job is bypassed when `goreleaser` failed after creating the release object. It therefore runs on
  every path that runs `goreleaser`: tag push, dispatch, full re-run, `--failed` and single-job
  re-runs. An existing release refuses everywhere; an undetermined answer (anything other than
  success or a `404`, after three tries) refuses too, except on attempt 1 of a tag push, where it
  warns and proceeds so an API error cannot block a first publication. Drafts are not seen, by
  design: GoReleaser keeps a release a draft until its uploads finish, so a failed upload leaves a
  draft, and a re-run creates a new release beside it rather than publishing over a live one.
  `--failed` and single-job re-runs resolve this workflow at the first attempt's commit, so they
  are covered only for runs whose first attempt already carried the probe.

## Composite Actions

Step-level shared logic lives in `.github/actions/<name>/action.yml` (distinct from reusable
workflows, which are job-level). Consumer repos reference one as a step:
```yaml
- uses: go-kure/.github/.github/actions/<name>@main
```

| Action | Purpose |
|--------|---------|
| `check-forbidden-terms` | No Downstream References guard. Runs the canonical `scripts/check-forbidden-terms.sh --full-tree` against the caller's checked-out tree. Drop it into a CI job on **every** event so a pull request and the merge queue produce identical results (scan parity — see `docs/standards.md`). |
| `check-doc-sync` | Documentation-sync Layer 2 (structure). Runs `scripts/check-doc-sync.sh` against the caller's `docs-map.yaml`. Requires `yq` on `PATH` — install it in the consumer's job before this step. |
| `check-doc-gate` | Documentation-sync Layer 3 (change-gate). Runs `scripts/check-doc-gate.sh` with `base-ref`/`root`/`skip` inputs. Requires `yq` on `PATH`. |
| `check-links` | Documentation-sync Layer 1 (link check). Runs `scripts/check-links.sh` against a `built-dir` the caller has already rendered (e.g. a Hugo build). Requires `lychee` on `PATH`. |
| `deploy-docs-push` | The write-and-push step of the callers' Deploy Docs workflow. Runs `scripts/release/deploy-docs-push.sh`: writes the version slot into the pages checkout, writes the site root only if `publish-policy.sh latest <label>` still prints `true` after a fresh tag fetch and the label is a tag at the source checkout's HEAD (a policy error, or a `true` for a label that is not, fails the step), and on a push rejected because the pages branch moved starts again from the new tip, keeping other slots' deploys, up to 5 attempts; any other push failure fails the step at once. With `remove: "true"` it deletes the slot instead (the callers' Manage Docs `remove-version`), with the same retry on a raced push; a slot missing from the pages branch fails the step. The caller builds the site and checks out the pages repository with its token. One `run:` step and `$SCRIPT_DIR` sibling calls only, so the consumers' `check-pin-impact.sh` follows everything it runs. Tests: `scripts/test/deploy-docs-push-test.sh`. |
| `pr-review-threads` | Runs `scripts/pr-review-threads.sh`: 2-pass AI review + assessment, then reconciles findings into resolvable PR review threads (create/reply/resolve/unresolve via the GraphQL API), deduped by fingerprint and auto-resolved on fix or false-positive verdict. Used only by `pr-review.yml` in this repo — a same-repo action, so it is pinned by SHA like any other (see `docs/standards.md`, "Same-repo composite actions and the pin-bump procedure"), not referenced with a relative `./` path. |

## Git Workflow

- **`main` is protected** — never commit directly to `main`
- Always create a feature branch from `main`:
  ```bash
  git checkout -b <type>/<description> main
  ```
- **Branch prefixes**: `feat/`, `fix/`, `docs/`, `chore/`, `ci:`
- **Conventional commits**: `feat:`, `fix:`, `docs:`, `chore:`, `ci:`, `build:`
- **Linear history** enforced — rebase only, no merge commits
- **Required CI**: `lint`, `test`, `build`, `rebase-check`
- **Stacked PRs get CI too**: `ci.yml` runs on every `pull_request` whatever its base branch.
  Editing a PR's title, body or base does not start a new run; push to re-run.
- Use `gh pr create` to open pull requests

## Agent gates (A1–A7)

Process rules for AI agents (Claude Code, Codex, and any other). They constrain *how* work is
done and are independent of any particular tool, harness or machine — everything below is
checkable from a clone of this repository.

| Gate | Rule |
|---|---|
| **A1** | Every factual claim in a plan or review carries a `file:line` actually read this session; anything uncitable goes in an explicit `ASSUMPTIONS` list. Recompute every number from source. Never cite your own uncommitted change as evidence of existing convention — check the base branch. |
| **A2** | Destructive operations require a *proven* dry-run, not an asserted one: print the exact command, then show the dry-run ran and what it output. A tool *accepting* `--dry-run` is not proof it honoured it. If it cannot be proven, say so and stop. Applies to `github-settings.sh --apply` and any org-settings mutation. |
| **A3** | "Stop" / "wait" means make no further edits and no further tool calls. One-line acknowledgement only. |
| **A4** | No merge-ready claim without per-item evidence. For this repo: `mise run verify` (everything CI runs — lint, checks, tests, forbidden-terms, links), plus code-and-docs in the same PR per `docs/standards.md`. |
| **A5** | Re-read your own diff for the recurring defect classes: a composite action's pin bumped without the drift-check ref that must move with it (both must reference the same commit — a stale drift-check ref reddens every consuming repo's CI independently of any single PR), `docs-map.yaml` left stale after a doc moves, and a settings-policy change applied without first previewing the drift (`github-settings.sh` dry-run output actually read, not just accepted). |
| **A6** | Any time you touch a changeset with an open PR, check for new comments or reviews since you last looked, before calling a round done. Enumerate every review thread, not just the top-level review list — a forge can carry several independent reviews over time, and an inline thread carries separate resolved/unresolved state from the review it belongs to. Per comment: push a fix commit, or state why not — silence is not a response. Mark the thread resolved once addressed. |
| **A7** | No bare internal identifier (gate ID, plan step, finding, round, run ID) in a plan, review, or comment without a short subject on first use. Every issue/PR reference is the full project path plus its sigil (`owner/repo#123`), never a bare number — except inside a comment posted on that same forge project, where the surrounding page already supplies the repo. **In this repo**, per the No Downstream References standard (`docs/standards.md`), a reference to any of the forbidden downstream repo names is never qualified even to resolve ambiguity — the qualified form is still a forbidden term. Reword to a generic functional reason and drop the number instead. |

## Questions?

Refer to:
1. `docs/standards.md` — go-kure org standards reference
2. `governance/repository-settings-policy.yaml` — machine-readable settings policy
3. `CONTRIBUTING.md` — contribution guidelines
