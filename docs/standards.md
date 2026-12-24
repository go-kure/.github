# go-kure Org Standards

This is the canonical standards reference for all `go-kure/*` repositories. It describes how
go-kure repos are configured and where they diverge from the workspace defaults.

## Why go-kure is Different

The go-kure repos are:

1. **Public open-source projects** — must accommodate external contributors
2. **Hosted on GitHub** — use GitHub Actions, not GitLab CI. Dependency updates are Renovate
   across all three repos here, via the shared preset this repo hosts and also extends on
   itself. `go-kure.github.io` — not a member of this table, see below — is the org's one
   remaining Dependabot repo. See [Dependency Management](#dependency-management).
3. **Released independently** — separate cadence from the downstream platform

## Organization Members

| Local dir     | GitHub repo         | Role                                                    |
|---------------|---------------------|---------------------------------------------------------|
| `kure/`       | `go-kure/kure`      | Kubernetes resource library (Go)                        |
| `launcher/`   | `go-kure/launcher`  | kurel CLI / OAM-native package manager (Go)             |
| `dot-github/` | `go-kure/.github`   | Org-wide community files + settings automation (Shell)  |

## Applicable Standards

| Standard            | kure     | launcher | .github  | Notes |
|---------------------|----------|----------|----------|-------|
| Agentic files       | Yes      | Yes      | Yes      | `.claude/CLAUDE.md` + `AGENTS.md` required in each repo |
| mise.toml           | Yes      | Yes      | N/A      | Same Go + golangci-lint versions as `meta/versions.env` |
| golangci-lint       | Modified | Yes      | N/A      | kure relaxes two linters during migration; launcher uses the full set |
| Container builds    | No       | No       | N/A      | kure is a library; launcher ships binaries via GoReleaser, no container |
| CI/CD               | Modified | Modified | Modified | GitHub Actions; kure + launcher call shared workflows hosted here |
| Dependency updates  | Same | Same | Same | Renovate (shared preset hosted here); `.github` extends its own preset — see [Dependency Management](#dependency-management) |
| Repository settings | Modified | Modified | Modified | Applied by this repo's `settings.yml` workflow |

## CI Platform

| Aspect           | Workspace Default    | kure                        | launcher                    | .github                     |
|------------------|----------------------|-----------------------------|-----------------------------|-----------------------------|
| Platform         | GitLab CI            | GitHub Actions              | GitHub Actions              | GitHub Actions              |
| Config file      | `.gitlab-ci.yml`     | `.github/workflows/*.yml`   | `.github/workflows/*.yml`   | `.github/workflows/*.yml`   |
| Shared workflows | `meta/ci-templates/` | Callers to `go-kure/.github`| Callers to `go-kure/.github`| Hosts the shared workflows  |

kure and launcher call the reusable workflows here for PR review, the `@claude` assistant and
releases. Their CI and Deploy Docs workflows are their own files, which run the shared composite
actions from this repository as steps. How the shared parts behave is described once, repo-neutrally,
in [`standards/github-workflows.md`](../standards/github-workflows.md), which both repos vendor
into their docs sites.

## Dependency Management

| Aspect | Workspace Default  | kure                     | launcher                 | .github            |
|--------|----------------|--------------------------|--------------------------|--------------------|
| Tool   | Renovate       | Renovate                 | Renovate                 | Renovate           |
| Config | `renovate.json`| `renovate.json`          | `renovate.json`          | `renovate.json` (self-extends the preset it hosts) |

### Shared Renovate preset

`renovate/shared.json` in this repo is the org-wide Renovate preset. Consumer repos
extend it with:

```json
{
  "$schema": "https://docs.renovatebot.com/renovate-schema.json",
  "extends": ["github>go-kure/.github//renovate/shared"]
}
```

What it encodes:

- **Lanes by dependency class** — what a bump of each class does:

  | Class | Patch | Minor | Major |
  |---|---|---|---|
  | Core libraries we code against (`k8s.io/**`, `sigs.k8s.io/**`, fluxcd and controlplaneio-fluxcd including the flux-operator chart pin and the flux2 tool, cloudnative-pg, external-secrets, helm.sh) | automerges | dashboard | dashboard |
  | First-party Go modules (`github.com/go-kure/**`) | opens a PR, never automerges | dashboard | dashboard |
  | Other Go modules | automerges | dashboard | dashboard |
  | Everything else (npm, container images, compose files, regex pins) | automerges | opens a PR for a hand merge | dashboard, for the managers the major gate lists below; any other manager's major opens a PR |
  | GitHub Actions, and the GoReleaser pin that the same manager reads | trusted lane automerges (see below); any other Action opens a PR for a hand merge | same | dashboard |

  A repository that disables a module keeps it out of every lane, a CVE fix excepted (it still
  reaches the module in the security lane, see "Vulnerability alerts" below); the go-deps sync
  moves those.

  Two exceptions are kept as they were: a docker-compose major opens a PR, because the major gate
  does not list that manager, and a GitHub Action outside the trusted lane never automerges, a
  patch included. An untrusted Action runs with the repository's token and a patch tag can be
  retargeted (the tj-actions incident), so only the short trusted allowlist automerges.

  Digest bumps keep their earlier behaviour: a Go digest of a non-first-party module
  automerges (several core modules are pseudo-version modules), a first-party digest waits on
  the dashboard, any other digest opens a PR. Renovate classifies a bump inside one
  pre-release line (`v0.2.0-rc.2` to `v0.2.0-rc.3`) and the step from the last pre-release to the
  final release as a patch, so a core library that sits on a pre-release automerges its
  pre-release bumps; Renovate proposes pre-releases only to a dependency that is already on one.
  The lane-policy test pins that classification.
- **Grouping** — mise toolchain, Go minors and patches split (so patch groups stay
  automerge-eligible), and ecosystem groups (kubernetes, sigs.k8s.io, fluxcd,
  cloudnative-pg) that follow upstream release cadence.
- **Patches and minors are offered separately** (`separateMinorPatch: true`, top level).
  Renovate reads it at lookup, before any rule that matches an update type, and without it a
  patch and a minor of one dependency share one candidate bucket: only the minor is offered, and
  a dashboard-gated minor would hide every patch behind it. It also puts a group's patch on its
  own branch, which matters because Renovate automerges a grouped branch only when every member
  automerges (AND) and holds it back when any member needs dashboard approval (OR): a minor on the
  patch's branch would hold it (`generate.ts` in Renovate takes `automerge` from `every` member
  and `dependencyDashboardApproval` from `some` member).
- **Every major update requires dependency-dashboard approval**, across every manager
  currently in use (`gomod`, `mise`, `dockerfile`, `github-actions`, `npm`) plus
  `customManagers` regex/jsonata entries (matched via `custom.*`) — not a blanket
  guarantee for a manager Renovate could enable in the future but this preset does
  not yet list. Majors routinely need coordinated changes (import paths, config
  migration) that an auto-created PR cannot carry.
- **The Go toolchain is pinned and gated**: the `go` dep (mise + gomod + a
  custom-managed `go`, if any repo ever adds one) and the `golang` container image
  require dashboard approval and carry an `allowedVersions` ceiling just above the
  Go minor the repos are on or moving to, so that minor's patches stay proposed and
  the next minor does not. Patches and the minor move are proposed separately
  (`separateMinorPatch`), so a repo still on the previous minor keeps seeing its
  patches. The ceiling is raised deliberately, together with the repos' move to the
  next Go minor, never by a bot.
- **Node bumps wait three days** (`minimumReleaseAge: "3 days"`, mise manager, `node`
  only). The mise datasource publishes a Node release before its Docker Hub image
  exists, so an immediate bump can name a `node:<version>` image tag that cannot be
  pulled yet and fails the job that uses it with `ImagePullBackOff`. The hold lets the
  image appear first. It sets no automerge and no group, so the automerge rules still
  decide the lane. No status check is posted for this hold (`statusCheckWhen`): Renovate
  runs aborted on go-kure/.github when one was needed, and the token's Commit statuses
  permission is unverified (go-kure/.github#488). The hold itself is unchanged.
- **Classes nobody may automerge wait for a tick on the Dependency Dashboard.** These classes
  carry `dependencyDashboardApproval: true`, so Renovate lists them there and opens the PR only
  when someone ticks the box: every gomod minor (the
  `kubernetes`, `sigs.k8s.io`, `fluxcd` and `cloudnative-pg` groups only rename the group and
  inherit the gate), the first-party group except its patches, a minor of a core library pin
  that is not a Go module (the flux-operator chart pin, the `flux2` tool), `go` itself and the
  `golang` image, and every major
  of the managers the major gate lists (gomod, mise, dockerfile, github-actions, npm and custom
  managers). A security fix is the exception: it opens unasked (see Vulnerability alerts below).
  Classes that need a person but are not gated (a patch or minor of an untrusted GitHub Action, a Docker or
  npm minor, a first-party patch, a digest of a non-Go pin) still open unasked, as a PR for a hand merge. A ticked PR keeps `needs-human`, because the person who asked for it merges it. The gate applies
  only to a branch that does not exist yet (Renovate's `processBranch` tests `!branchExists`
  before `dependencyDashboardApproval`), so a PR already open stays open and keeps being rebased.
- **Automerge** for mise patch/digest and minor (minor except `flux2`, a core library), gomod
  patch/digest, a patch of everything else (see the lanes above), and the trusted
  GitHub Actions lane described below — never for `github.com/go-kure/**` gomod
  deps (a security fix is the one exception, see Vulnerability alerts below), since cross-repo bumps carry release-ordering constraints (launcher must
  not lead the kure release it imports; see launcher's `check-kure-dep-sync`
  guard). `automergeStrategy: "rebase"` makes an automerged PR request the same
  rebase method the merge queue uses, never squash.
- **Trusted GitHub Actions lane** (`groupName: "github-actions-trusted"`) — a
  small, deliberately short allowlist (`go-kure/.github` itself, plus `actions/checkout`,
  `actions/cache`, `actions/setup-go`, `actions/setup-node`,
  `actions/create-github-app-token`, `actions/download-artifact`,
  `actions/upload-artifact`, `anthropics/claude-code-action`, and the GoReleaser pin
  `goreleaser/goreleaser`) automerges on
  digest/minor/patch; every other GitHub Action stays in the
  plain `github-actions` group and needs human review (`needs-human`). The lane is not
  only GitHub-maintained actions. Most `actions/*` entries are there because they are
  small, widely used and low in blast radius; `actions/setup-node` is the same class as
  `actions/setup-go` and was missing from the list. `actions/create-github-app-token`
  is GitHub-maintained but fails that test: `release.yml` hands it the GitHub App
  private key as its `private-key` input. It is on the list by the repository owner's
  decision of 2026-11-20, for digest, minor and patch bumps only. The third-party
  actions the workflows use besides `anthropics/claude-code-action`
  (`sigstore/cosign-installer`, `peter-evans/rebase` and `anchore/sbom-action`) stay out
  of the lane, and the policy test holds a case for each. `anthropics/claude-code-action` is
  third-party and does not meet that test: the `claude.yml` workflow runs it with the
  `CLAUDE_CODE_OAUTH_TOKEN` secret, read access to contents, pull requests, issues and
  actions, and `id-token: write`. It is on the list by the repository owner's decision, and
  that decision covers digest, minor and patch bumps only. A sibling action of the same
  publisher is not covered, because the list matches exact names.
  `goreleaser/goreleaser` is not an action: it is the `version:` pin of
  `goreleaser-action` in `release-publish.yml`, which the `github-actions` manager
  reads as that dependency. It joins by the repository owner's decision of
  2026-11-20, for digest, minor and patch bumps only. The pin is meant to equal
  the org-wide `REQUIRED_GORELEASER_VERSION` (the comment at the pin in
  `release-publish.yml` says so). That version is kept outside this repository, so
  an automerged bump here can lead it until it is moved separately. A major on
  a trusted-lane action is excluded from automerge by this rule's own
  `matchUpdateTypes`, not merely by the dashboard-approval gate above — that gate
  blocks branch/PR creation, not merging a branch a human already approved. The
  two groups are kept separate (not one `github-actions` group with mixed
  automerge) because Renovate ANDs automerge across every member of one grouped
  branch — folding a trusted action into the same branch as an untrusted one
  would either wrongly automerge the untrusted bump or wrongly hold the trusted
  one hostage. See "Adopting the trusted Actions lane" below for what a consumer
  repo must check before relying on this.
- **Vulnerability alerts** — `vulnerabilityAlerts.enabled: true` raises a PR for a known-CVE
  dependency immediately, bypassing `minimumReleaseAge`/schedule/`dependencyDashboardApproval`
  gates. Renovate's option text reads "Config to apply when a PR is needed due to a vulnerability
  in the existing package version", and its default object sets
  `dependencyDashboardApproval: false` and `prCreation: "immediate"`, forced over every rule, so
  an alert opens even where a rule gates the class. The block's own `enabled: true` is forced
  the same way, so a module that a `packageRules` entry disables with `enabled: false` still
  gets its CVE fix; the one limit is a file `ignorePaths` drops (the `**/testdata/**` rule
  below), which is never extracted, so no alert reaches it. The block is the security lane:
  `automerge: true` with `labels: ["dependencies", "security", "unattended"]`, so a security fix
  merges itself on a green pipeline, minor and major included. Because the block is forced over
  whatever rule matched, and no `packageRules` entry can tell an alert apart, an advisory on a
  first-party module would automerge as well; the policy test pins that case.
  `osvVulnerabilityAlerts: true` additionally consults the offline osv.dev database — the
  only alert source for GitLab-hosted consumer repos, since GitHub's own Dependabot-alert
  integration this preset also benefits from is platform-specific to repos hosted here. OSV
  covers gomod/npm/pypi/maven/… datasources; it does not cover `docker`, `dockerfile`,
  `github-actions`, `mise` or other non-package-manager pins.

- **Go `testdata` trees are out of scope** — a top-level `ignorePaths` entry `**/testdata/**`
  drops every file under a `testdata/` directory before any manager extracts it, backed by a
  `packageRules` entry matching the same paths with `enabled: false`. Renovate's inherited
  `:ignoreModulesAndTests` default skips `examples/`, `test/`, `tests/` and `__fixtures__/` but
  not Go's `testdata/`, so a fixture a default manager happens to match (a `values.yaml` with a
  placeholder image, via `helm-values`) drew a permanent "Package lookup failures" block on a
  consumer's Dependency Dashboard, and a fixture with a real image would draw a genuine bump PR
  rewriting it away from its expected output. `ignorePaths` is the guarantee and the rule is the
  fallback, not the other way round: a vulnerability alert appends a synthetic rule after every
  authored one whose `force` block sets `enabled: true`, so a vulnerable dependency in a fixture
  that reached package rules would be looked up and PR'd despite the rule (verified on Renovate
  44.14.10, 44.42.0 and 44.65.3; the lane-policy test pins it). `ignorePaths` is not mergeable —
  a value set in a preset or a consumer replaces the inherited list rather than extending it —
  so the preset restates the inherited entries in full (Renovate 44.253.3 added
  `**/.mise/locks/**` and `**/.config/mise/locks/**` to both inherited lists, so the preset
  carries them too). `:ignoreModulesAndTests` also ships a
  manager-level override, `nuget.ignorePaths` (it keeps `test/` and `tests/` in scope for NuGet),
  and Renovate merges that over the top-level list for that manager, so the preset restates the
  NuGet list too, with the same entry added; the lane-policy test fails if the installed
  Renovate's own lists ever carry an entry the restated copies lack, and separately if any
  manager-level override, inherited or authored, stops dropping a `testdata/` file. The rule is
  what still applies where a consumer's own list replaced the preset's: a consumer's top-level
  `ignorePaths` replaces the top-level list for every manager without an override, and a
  consumer's `nuget.ignorePaths` replaces the restated NuGet one (a top-level consumer value
  leaves the preset's `nuget` block intact, since manager objects merge rather than replace).
  There, `enabled: false` skips the lookup, with no warning and no PR, while the dependency
  still appears under the dashboard's detected dependencies.

- **Lane labels** — every PR gets exactly one of `unattended` (Renovate merges it once checks
  pass — do not review, merge, or close it) or `needs-human` (blocked on a human). Set via
  `labels`, never `addLabels`: `labels` is a scalar that the last matching rule overwrites, while
  `addLabels` unions across every matching rule and can never be removed by a later one — building
  this on `addLabels` would let a rule advertise "this will automerge" and a later
  `automerge: false` rule leave the label in place regardless. The one `labels` outside
  `packageRules` is the `vulnerabilityAlerts` block, which sets the `unattended` lane together with
  `automerge: true` for a security fix. See [Labels](../standards/labels.md)
  for the label definitions.

Repos add repo-specific rules (e.g. `postUpgradeTasks` running the repo's own
`scripts/sync-versions.sh generate` so generated docs move in the same commit as the
version bump) in their own `renovate.json` on top of the preset.

#### Adopting the trusted Actions lane

A consumer repo gets the trusted lane automatically by extending the preset — but
inheriting the preset is not the whole job. Before relying on it:

1. **Know what's inherited.** The trusted allowlist, its `digest`/`minor`/`patch`
   restriction, the `github-actions-trusted` grouping, and the `unattended` /
   `needs-human` lane labels all come from this preset unchanged. A consumer does
   not repeat any of this in its own `renovate.json`. The allowlist matches by
   dependency name, so a consumer that pins one of the listed actions itself,
   `anthropics/claude-code-action` included, gets the same automerge for that pin.
   The same holds for a consumer's own `goreleaser/goreleaser` pin, which the
   `github-actions` manager reads from a `goreleaser-action` `version:` input. The
   `extractVersion` entry that keeps that pin bare is not part of the preset, so a
   consumer that wants a bare version adds its own (the GoReleaser paragraph under
   "Policy test" below shows it).
2. **Check for a consumer override that would undo the split.** A `packageRules`
   entry in the consumer's own `renovate.json` matching one of the trusted
   `matchDepNames` can re-fold it into a different group or turn off its
   automerge, silently defeating the tier separation — later rules overwrite
   earlier scalars, and a consumer's own rules apply after the extended preset's.
   `go-kure/kure`'s `renovate.json` did exactly this: a `groupName: "github-actions"`
   override on `go-kure/.github`, added to fold in a since-removed customManager
   dependency (go-kure/kure#813), re-merged that one trusted dep back into the
   plain, human-reviewed group. Removing the override once its original purpose
   is gone is the fix — not adding a competing rule.
3. **Derive any second checkout of a pinned action from its own `uses:@<sha>`
   pin, never a second literal pin.** A consumer that checks out `go-kure/.github`
   a second time — to byte-compare a vendored script against its canonical source,
   for example — must resolve that checkout's `ref:` from the action's own pin at
   CI-run time, not from an independent `ref: <sha>` literal a human or a
   customManager has to keep in step by hand. See go-kure/kure#813 for the
   worked migration off a two-pin, customManager-assisted design onto this
   single-pin one.
4. **Wire up re-vendoring if a local copy exists.** A consumer keeping its own
   copy of a canonical script needs a `postUpgradeTasks` entry on that dep's
   `packageRules` matcher (command, `fileFilters`, and the runner-side command
   authorization that lets Renovate actually execute it) so the vendored copy
   updates in the same PR as the pin bump — otherwise the pin and the vendored
   content drift apart silently.
5. **Inheriting the preset does not install the consumer-side safeguards.**
   The required consumer CI checks and the pin-impact-acknowledgment behaviour
   (see "Pin-impact-ack" below) are each repo's own responsibility, defined in
   that repo's own `.github/workflows/ci.yml` and `scripts/check-pin-impact.sh`
   — the shared preset only decides which updates get created and which
   automerge without review.
6. **Verify the effective configuration before considering adoption complete.**
   Resolve the consumer's actual `renovate.json` (preset plus any local
   overrides) and confirm a representative trusted-lane dependency bump lands in
   `github-actions-trusted` with `automerge: true`, and that any first-party
   dependency the consumer excludes from automerge still resolves to
   `needs-human`. Do not assume extending the preset is sufficient without this
   check — item 2 above is exactly the failure mode it would have caught.

This procedure is documentation for adopting the existing trusted lane in a repo
that already extends this preset — it does not enlarge the trusted allowlist and
it is not a general onboarding framework for new repositories.

#### Policy test

`scripts/test/renovate-lane-policy-test.mjs`, run by `mise run test` and the required `test` CI
context, runs Renovate's own `applyPackageRules` resolver over a matrix of representative
dependency-update paths — one or more per `packageRules` entry — and asserts each resolves to
exactly one lane label. It also asserts, structurally over the config itself, that no rule sets a
lane via `addLabels`, that every `automerge: false` rule sets `needs-human`, and that every
`automerge: true` rule sets `unattended`. A `packageRules` entry with no matrix case exercising it
is a hard failure, so a new rule cannot go unverified by omission. A separate matrix covers the
`vulnerabilityAlerts` path, which bypasses `packageRules` entirely via a synthetic rule Renovate
injects at fetch time: the block may set `labels` only as the complete security-lane pair
(`automerge: true`, labels with `unattended` and no `needs-human`), and the matrix pins that an
alert resolves to that lane on a gated minor, a gated major and a first-party module.

The test runs against the installed `renovate` package's own rule resolver, not a reimplementation
of Renovate's semantics — pinned in `scripts/test/renovate-version`, read by both `mise run test`
and the `test` CI job. Nothing bumps this pin automatically; raise it deliberately when adopting a
newer Renovate major, in step with `CI_RENOVATE_IMAGE` on the workspace side so the version this
test resolves against does not drift from what actually runs the config. The pin's `engines.node`
must accept the Node release that `ci.yml`, `renovate-cache-seed.yml` and `mise.toml` install.

The `test` CI job restores the installed tree (`.renovate-lane-test`) from the cache. The key names
the runner OS and architecture, the Node major, this pin and a cache period, so a bump of the pin is a
cache miss. On a miss the install runs inside a 480-second budget: a try is limited to 420 seconds, a
try that ran out its limit is not retried, and a try that failed fast is retried once with what is
left. The job timeout is 15 minutes, so a worst-case install still leaves time for checkout and the
validators. There is no lockfile, so a cold install resolves transitive dependencies at install time.

The `test` job never saves the cache. A pull request run can read a cache saved on the default branch
but saves only under its own merge reference, which no other run can read, so the separate
`renovate-cache-seed.yml` workflow saves the cache on the default branch. It runs on a push that
changes the pin or that workflow, daily, and on a manual run. The job runs only on `main`, so a manual
run on another ref does nothing. Its timeout is 15 minutes, the same as the `test` job, so a worst-case
install still leaves time for the save. A cache that nothing reads for 7 days is evicted, and the daily
run reads it. A run that starts before the seed has saved the cache of a new period, or after an
eviction, installs cold.

The cache period is the number of whole 14-day spans since the Unix epoch, read with `date` in both
workflows. The shared cache server deletes an object 30 days after it was written, and a read does
not extend that. The daily seed run only reads the cache once it exists, so without a changing key the
object could be deleted while the cache server still lists the key, and a restore would fail. A new key
every 14 days forces a new write long before that. A red `seed` check on `main` means only that the
seed install failed; it blocks nothing. `scripts/test/renovate-cache-seed-contract-test.sh` asserts
that the seed workflow and `ci.yml` use the same cache key and path, that both keys end in the cache
period, that `ci.yml` never saves the cache, and that the seed job runs only on `main` and has a
timeout.

This preset and the workspace-default preset that GitLab repos consume are **asserted
equivalent** by an automated parity check on the workspace side, which runs on every pipeline
there and goes red on drift. Equivalence is asserted after normalizing the differences the two
platforms force: the GitLab-CI ↔ GitHub-Actions manager swap, the matching `groupName` rename,
and the downstream first-party matcher entries this public copy cannot carry. Everything that is
policy — which rules exist, in what order, with which `automerge`, `allowedVersions` and
`dependencyDashboardApproval` flags — must match.

This copy is deliberately the narrower of the two: it is public and upstream-only, so it carries
no matcher naming any downstream module (see § No Downstream References). A downstream consumer
adds its own first-party matchers, including any automerge exclusion for them, on top. The parity
check strips exactly those entries before comparing, and no others — so any divergence beyond the
platform-imposed ones still fails.

**Practical consequence:** a change to `renovate/shared.json` very likely needs a matching change
on the workspace side, or that side's pipeline breaks. Landing one without the other is not a
silent no-op.

Correction, recorded so it is not reintroduced: a previous revision of this paragraph claimed
that no such parity check existed, and that equivalence had already lapsed by more than a manager
swap. **Both claims were wrong.** The check does exist, and it was green immediately before the
upstream-only change above — that change is what broke it, and the resulting red pipeline is what
surfaced the error. The earlier claim was made after searching for the check by a similar name,
finding a different script that compares a different pair of files, and concluding from its
absence that nothing compared the presets.

`.github` now onboards itself onto Renovate too, via a `renovate.json` that
self-extends the preset hosted here — closing a real gap: this repo's own
mise-pinned tools (actionlint, shellcheck, yq, lychee, node) had no updater of
any kind while it stayed Dependabot-only, since Dependabot has no mise
ecosystem and cannot read a bare version file. No bot-side change was needed:
the runner's `--autodiscover-filter=go-kure/*` already matches this repo, and
the same PAT already reaches it. `go-kure.github.io` (not a member of this
table — it hosts rendered site content, not application code) is the one
repo left in the org on Dependabot, for its single `github-actions` ecosystem.

`.github`'s own `renovate.json` adds one `customManagers` regex entry, for the
git-cliff version in `mise.toml` (`GIT_CLIFF_VERSION` under `[env]`), the one place
the version is written. `scripts/release/install-git-cliff.sh` reads it from there,
so `ci.yml`, `mise run verify` and both shared release workflows install the same
version, and the script verifies the release signature against a pinned key first
(see `standards/release-process.md`). The line carries a
`# renovate: datasource=github-releases depName=orhun/git-cliff` comment, so a bump
is one edit and the release tests run on the binary the releases use. A consumer's `mise.toml` git-cliff pin is
tracked separately by that consumer's Renovate, so the release binary and a
local preview can still differ for the time between the two bumps.

`.github`'s own `renovate.json` also carries one `packageRules` entry for the
GoReleaser version that `release-publish.yml` passes to `goreleaser-action` as
`version:`. Renovate reads that input as a `goreleaser/goreleaser` dependency and
writes the release tag (for example `v2.19.0`); the org-wide
`REQUIRED_GORELEASER_VERSION` is a bare version that its check compares as a
string. The entry sets `extractVersion: "^v(?<version>.*)$"` for
`goreleaser/goreleaser`, so a bump writes the bare version (`2.19.0`). Without it each GoReleaser bump needs a hand edit to remove the
`v`. That pin is also a member of the trusted GitHub Actions lane in the shared preset
(see "Trusted GitHub Actions lane" above): a digest, minor or patch bump automerges, a
major waits on the dashboard. Only the lane rule comes from the preset; the
`extractVersion` entry stays in this repository's own `renovate.json`.

#### A Renovate PR that stays out of the merge queue

kure-bot enables auto-merge on each automerge-lane Renovate PR when it opens. In `go-kure/kure`
and `go-kure/launcher`, auto-merge then adds the PR to the merge queue when the required checks
(`lint`, `test`, `build` and `pr-review / AI Code Review`) pass. Across 37 merged bot PRs in the two
repositories, 30 were queued by kure-bot alone. In one case, `go-kure/launcher#1561`, the PR stayed
out of the queue with all four checks green, and a person queued it by hand. The cause of that case
is not proven. Tracker: `go-kure/.github#398`.

A failed `build` check from a cancelled duplicate run does not explain the stall on its own. Every
bot PR gets its labels after it opens, and until go-kure/kure#1504 each label event started a CI run
in `go-kure/kure` and `go-kure/launcher`, where `cancel-in-progress` cancels the competing runs.
GitHub does not promise which one survives. The `build` job used to run
with `if: always()` and its script exits with an error when a job it needs was cancelled, so a
cancelled run could leave a failed `build`. In `go-kure/kure` and `go-kure/launcher` the job now
runs with `if: ${{ !cancelled() }}`: a run cancelled before the gate starts reports `build` as
cancelled, not failed, while a `build` that already finished keeps its result. 12 PRs that queued
without a person carry both a failed and a passing `build`.

The one open lead is the run order. In `go-kure/launcher#1561` three runs started within two
seconds (43440263429, 43440265522 and 43440265819). Concurrency kept the middle run, which
passed, and cancelled the newest. In every other sampled PR where concurrency cancelled a run,
the surviving run was the newest. The
hypothesis, not proven, is that auto-merge follows the newest check suite. The `ci.yml` of
`go-kure/kure` and `go-kure/launcher` no longer declares `labeled`, so the labels a bot PR gets
start no run; whether that ends the stall is not measured.

**Check before you act.** Treat a Renovate PR as a suspected match only when all of these hold, 10
minutes after the last required check passed:

1. Auto-merge is enabled and the PR is not in the merge queue (`isInMergeQueue` is false).
2. The four required checks are green at the head commit.
3. No review thread is unresolved, and no review requests changes (`reviewDecision` is not
   `CHANGES_REQUESTED`). Either one blocks the PR for a known reason.
4. The newest `CI` run for the head commit (`gh api "repos/<owner>/<repo>/actions/runs?head_sha=<sha>"`,
   highest run id) is `cancelled`, and an older `CI` run passed.

A PR that meets 1 to 3 but not 4 does not match this pattern. Do not assume the cause is known.
Record `mergeStateStatus`, the thread count and the check runs of the four required names on
`go-kure/.github#398`.

**Recovery.** A disable and re-enable of auto-merge did not queue `go-kure/launcher#1561`,
twice. What worked was a new head: Renovate force-pushed a rebased head, one fresh run went green,
and `gh pr merge --rebase <number>` queued the PR within seconds. To get a new head, ask Renovate
to rebase the PR with the rebase box in its PR body. That exact route is not tested here.

### GitHub Actions pinning

Every third-party action is pinned to a full 40-character commit SHA, with the
tag kept as a trailing comment so Dependabot still bumps it:

    uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7

A tag is a mutable pointer. In March 2025 (CVE-2025-30066) an attacker moved the
tags of `tj-actions/changed-files` onto a poisoned commit and ~23,000 repositories
executed it. `scripts/check-action-pins.sh` fails CI on any unpinned ref;
`actions.sha_pinning_required` in `governance/repository-settings-policy.yaml`
enforces the same rule at the org level, independently. The script prints one
`check-action-pins: pinned <file>: <ref>` line for each SHA-pinned ref it
accepts, before its totals line, so a PR that only moves a pin has a line about
its own change in the verify output.

Exempt: `./local-action` paths, `docker://` refs, and first-party *reusable
workflow* refs (`go-kure/*/.github/workflows/x.yml@main`), which are governed
by this org's branch protection. First-party *composite action* refs
(`go-kure/*/.github/actions/x@main`) are **not** exempt — see below.

Consumer repos run the same checker as a composite action — do not vendor a copy.
Pin it like any other action. This organization publishes no tags on `.github`, so
the ref is a `main` commit with `# main` as the trailing comment, and Dependabot
cannot bump it — it is maintained by hand. The SHA below is an example of the
shape, not a recommendation: it predates the `FIRST_PARTY_WORKFLOW_RE` override
described further down, so a consumer that relies on the override must pin a
`main` commit at or after the one that merged go-kure/.github#154 — take the
current one from `gh api repos/go-kure/.github/commits/main --jq .sha`:

    uses: go-kure/.github/.github/actions/check-action-pins@1793023365e5af6923e9bb6b424fcea1dca1279e # main

Enabling `sha_pinning_required` covers actions from this organization too — a
`go-kure/.github/.github/actions/x@main` reference is rejected at runtime just
like a third-party one. Reusable workflows (`go-kure/.github/.github/workflows/
x.yml@main`) are exempt by GitHub's own rule and deliberately stay on `main`;
`scripts/check-action-pins.sh` draws the same line.

The exemption is go-kure-only by default. A consumer organization that publishes its
own reusable workflows widens it by setting `FIRST_PARTY_WORKFLOW_RE` in the checker's
environment — on the composite-action step (`env:`) or the local task — for example
`'^(go-kure|acme)/[^/]+/\.github/workflows/[^@]+@'`. The pattern is consulted only for
refs of the reusable-workflow shape (`owner/repo/.github/workflows/file.yml@ref` — a
`.yml`/`.yaml` file directly under `.github/workflows/`, since a composite action can live
in any directory but only such a file can be a reusable workflow), which is fixed in the
checker, so it can only narrow *which* reusable workflows count as first-party — even a
permissive `'^acme/'` cannot exempt a composite or plain action.
Because an override weakens a security check, the checker prints
`NOTE: FIRST_PARTY_WORKFLOW_RE override in effect: <pattern>` on stderr whenever a
non-default pattern is active, so a widened run is visible in the log.

**Known gap:** Dependabot rewrites the trailing tag comment together with the SHA
when it bumps a pin, but has documented edge cases where it resolves to an
untagged branch-HEAD commit and leaves the comment stale
(dependabot/dependabot-core#14716, #13466, #7912). `check-action-pins.sh` only
verifies the ref is a 40-hex SHA — it cannot detect a comment that no longer
names the commit's actual tag. Treat a suspicious version comment as a reason
to check the SHA by hand, not as ground truth.

**Same-repo composite actions and the pin-bump procedure.** A first-party composite
action that lives in this repo (e.g. `.github/actions/pr-review-threads/`) is pinned
by SHA in `.github/workflows/pr-review.yml` exactly like any other action above — but
because the action and its consumer both live here, a PR can edit the action's
delegate code without touching the pin at all, silently leaving the pinned reference
running stale code until someone remembers to bump it by hand.

`scripts/check-pin-bump.sh` closes that gap in CI: it diffs the PR against its base
ref, and if any of `.github/actions/pr-review-threads/**`, `scripts/pr-review-threads.sh`,
or `scripts/lib/prt/**` changed, it fails unless `.github/workflows/pr-review.yml`'s
pinned SHA also changed. It only checks that the pin *moved*, not that it points at a
reachable commit — see the bootstrap note below for why.

Bootstrapping a same-repo action is a two-PR sequence, because this repo merges via
rebase, which rewrites every commit's SHA — so no SHA known while the PR is open can
ever be the SHA that ends up on `main`:

1. **PR1** lands the action and its delegate scripts. Prefer landing them **without** wiring
   up a `uses:` call site at all: `check-pin-bump.sh`'s "no prior pin on the base ref"
   bootstrap exception passes trivially whether or not a pin line exists yet
   (`scripts/check-pin-bump.sh:59` returns OK before ever looking for one), so PR2 can add
   the `uses:` line for the first time, pointing straight at PR1's real merged SHA — no
   placeholder, no outage window, in one atomic step.
   **Only if PR1 must also activate the call site** (wiring up `uses:` immediately) is a
   placeholder needed, and only then is all-zeros (or any other 40-hex value) genuinely the
   right choice: the action does not exist at any commit reachable from `main` yet, so
   all-zeros, `main`'s own tip, and every earlier `main` commit alike fail to resolve the
   action's path for the whole PR1-to-PR2 window — activating early is what creates this
   cost, not bootstrapping itself; see the non-bootstrap rule below for the case that *can*
   avoid it while still activating in PR1.
2. After PR1 merges, **PR2** adds or replaces the `uses:` line with the real, now-final SHA
   of the merged commit on `main`.

**No PR to this repo that modifies the composite action can ever be validated live by its own
CI.** The reusable-workflow pin (`pr-review-caller.yml`'s `uses: go-kure/.github/.github/workflows/pr-review.yml@main`)
resolves the entire called workflow's content — including every nested action pin — from `main`
at call time, not from the calling branch: this is true for every PR on this repo, self-referential
by construction, not a bug in a given PR. A PR editing `.github/actions/pr-review-threads/**`,
`scripts/pr-review-threads.sh` or `scripts/lib/prt/**` therefore has its own reconciliation
mechanics (quarantine outcomes, the accounting invariant, thread create/resolve) run against
`main`'s pre-merge code on every CI pass it gets, never its own. This was confirmed live on #180:
its own CI log printed `main`'s real SHA instead of the branch's own placeholder pin. The local
test suite plus a static review lens (`nah run codex`) are not a lesser substitute while this gap
exists — they are the only coverage this class of PR gets before merge.

**Operational constraints on the PR1-to-PR2 window.** `pr-review / AI Code Review` is a required
check on kure and launcher (deliberately not on `.github` itself — see
`governance/repository-settings-policy.yaml`'s comment for why), so whatever the placeholder does
for that window — resolves stale code, or fails to resolve at all in the bootstrap case — is live
on every PR to *both* consumer repos, not just this one. **PR2 must land as soon as possible after
PR1 merges; the window must not span a working day.** If it must stay open longer than that, or the
placeholder breaks review outright, and *only this pin window* needs to pause (not a genuine
org-wide incident — see `docs/pr-review-threads.md`, "Incident procedure" for that broader case),
set a **repository-level** override of `PR_REVIEW_THREADS_MODE=off` on **each affected caller**
(kure, launcher — both, since the placeholder is live on every PR to both the moment PR1 merges,
per the constraint above) rather than the org-level variable, which would silence review on every
repository in the org instead of just the ones this window actually touches. A repo-level override
set on `.github` itself is not meaningless — the reusable workflow resolves this variable against
the **caller's** repository (full mechanics: `docs/pr-review-threads.md`, "Incident procedure"),
and `.github` is itself a caller via its own `pr-review-caller.yml` — so such an override does
affect `.github`'s own PR reviews, it just has no effect on kure's or launcher's.
**After PR2 lands, a consumer PR whose required check already failed during the
window needs a fresh run to pick up the fix** — GitHub resolves a reusable-workflow `uses:` line
once per run and re-running only the failed job reuses that same stale resolution; re-run every
job (or push a new commit) rather than just the failed one.

Every later PR that touches the action's delegate code needs the same two-PR sequence as
the bootstrap, not a single PR: rebase-merge still rewrites the commit's SHA on landing, so
no SHA known while the PR is open can be the one that ends up on `main`. The first PR lands
the code changes and bumps the pin to **the branch's own base-ref tip SHA** (never all-zeros,
and never an arbitrary earlier real SHA — with an inline comment marking it as pending); the
second bumps it to the real merged SHA. Unlike the bootstrap, `check-pin-bump.sh` requires the
pin to visibly *move* on the first PR — the current pin at `main` is not itself a valid
placeholder value, since leaving it in place would fail that check (there is a prior pin to
compare against here, unlike the bootstrap's "no prior pin" exception); the base-ref tip always
satisfies this too, since `main` advances with every merge. Dependabot cannot open this PR
for you — it doesn't track same-repo paths as a dependency, so this stays a manual, two-PR
habit for every change to the delegate code.

**The base-ref tip is content-identical to the current pin only under a normal, non-interleaved
sequence** — one delegate-code change in flight at a time, each completing its own PR1/PR2 pair
before the next starts. `check-pin-bump.sh` compares pin *strings*, not trees, and only across
one PR's own base...head range: if a second delegate-code PR branches from `main` before an
earlier one's PR2 has landed, and picks that earlier PR1's merged-but-not-yet-repinned tip as
its own base-ref tip, the guarantee breaks — that tip carries code `check-pin-bump.sh` never
compared against the still-live placeholder pin, because the comparison it ran belonged to the
first PR, not the second. Keep same-repo delegate-code PRs serialized (one in flight at a time)
to preserve the guarantee; do not rely on it across overlapping PRs. The guarantee also covers
only the file-scoped delegate-code paths `check-pin-bump.sh` diffs — it says nothing about
`docs/standards.md` itself, which the action reads from its pinned checkout and injects into
its model prompts (`scripts/pr-review-threads.sh:255-260`, `scripts/lib/prt/model.sh:494,524`
inject it as `PROJECT STANDARDS:`). Once PR1 pins the base-ref tip, that pin — and everything the
action reads from it, including `docs/standards.md` — is fixed for the whole PR1-to-PR2 window;
the actual risk is *earlier*: an unrelated, docs-only commit landing between the previous real pin
and the moment PR1 selects its base-ref tip is invisible to the delegate-path guard, so the newly
selected tip's `docs/standards.md` content can silently differ from what the previous pin carried,
changing review behavior even though the delegate code stayed content-identical.

Serialization protects delegate-code *content*, not the *interface* between the action and its
caller: `.github/workflows/pr-review.yml`'s own call site is not pinned — consumers pull it live
from `main` via `@main` — so if PR1 changes the action's inputs/outputs
(`.github/actions/pr-review-threads/action.yml`) and updates
that call site in the same commit, the live call site and the still-pinned old action version go
out of sync for the whole PR1-to-PR2 window regardless of serialization — PR2 only re-points the
pin at PR1's already-merged SHA, it carries no code change of its own, so an interface change
introduced *in* PR2 would never actually ship. Instead: land the interface change on the action
side in PR1 (with the old interface still honored, so the still-pinned base-ref tip and the new
call site can coexist), and defer updating the call site to *use* the new interface until PR2,
once the pin points at a commit that actually has it.

### Pin-impact-ack (consumer-side gate on this repo's own pin)

The inverse direction from the rest of this section: kure and launcher each pin `go-kure/.github`
itself by SHA (same convention as any other action), and each runs its own `pin-impact` CI job —
defined in **that consumer's own `.github/workflows/ci.yml`, not centrally here** — that gates a
pin bump on what it actually touches. `scripts/check-pin-impact.sh` (lives in the consumer repo)
diffs the old and new SHA, and intersects the changed files with the paths that repo's own `uses:`
lines actually reference — "changed" and "consumed" are different sets; a file like
`standards/labels.md` routinely shows up changed but not consumed, since it's governance prose, not
something either repo's CI executes. A changed-and-consumed path (in practice, almost always
`scripts/check-doc-gate.sh`, the one script kure/launcher invoke directly rather than via a
composite action) fails the job and blocks merge until the gate passes with a human's
acknowledgment: the `pin-impact-ack` label, set after reviewing the diff.

**Same-repository pull requests only.** The gate forces `PIN_IMPACT_ACK=false` on a fork pull
request, regardless of labels, and the strip step below never runs there: a fork pull request has no
acknowledgment path at all. The rest of this section is about a same-repository one.

**Adding the label starts no run** (go-kure/kure#1504). Neither repository declares the `labeled`
trigger: a label added seconds after a push started a second run for the same commit, that run
cancelled the first, and a run cancelled before a job started cannot be re-run. So where the gate
has already failed: review the diff, add the label, wait for the run to end, then re-run its failed
jobs:

```bash
gh run rerun <run-id> --failed
```

The gate reads the pull request's labels live, so the re-run sees the label. Removing a label still
starts a run (`unlabeled`), so withdrawing an ack is evaluated on its own.

**An ack does not outlive a push.** On `synchronize` and `reopened`, each repository's
`scripts/strip-stale-ack.sh` removes `pin-impact-ack` unless it was applied after that run was
created. A run's creation time is the same on every re-run, so the re-run that honours a new ack
does not strip it, although it replays the same event. Equal times strip, as does a time the script
cannot read, and a removal that fails leaves the ack ignored for that run. One limit: a re-run of an
*older* head's run keeps an ack applied for a newer one. Only that older commit's checks can turn
green, and the current head does not inherit them.

### Vulnerability gating (govulncheck)

`scripts/govulncheck-gate.sh` turns a `govulncheck -format json` report into a CI verdict:

- **Exit 0** — no reachable advisory outside the allowlist.
- **Exit 1** — at least one unallowed *reachable* advisory (a trace frame names a
  function that is actually called — not merely a required-but-unused dependency).
- **Exit 2** — the report is missing, empty, or unparseable, or an allowlist lookup
  failed (`grep` ended with a status other than 0 or 1). This is a distinct,
  fail-**closed** outcome: an unparseable report or a failed lookup is treated as an
  unknown verdict, never as "no findings". A crashed or truncated scan must not read
  as clean.

Consumer repos run it as a composite action, pinned the same way as
`check-action-pins` above:

    uses: go-kure/.github/.github/actions/govulncheck-gate@1793023365e5af6923e9bb6b424fcea1dca1279e # main

It takes inputs `report`, default `govulncheck.json`; `allowlist`, a space-separated list of
OSV IDs, default empty — do not vendor a copy. Every allowlist entry must carry a
written justification (the reachable path, and why no version bump clears it) in the
comment above it in the consuming workflow; an entry with no justification is a bug,
not a waiver.

This script is duplicated verbatim in the `meta` repo for the GitLab side, which
cannot read files from this repo (`include:` transports YAML only). Change both, or
they drift.

## Container Builds

Not applicable. kure is a library with no binary output. launcher ships binaries via GoReleaser,
not container images. `.github` is not an application.

## golangci-lint Configuration

| Aspect     | Workspace Default   | kure                | launcher        | .github |
|------------|-----------------|---------------------|-----------------|---------|
| Strictness | Full linter set | Relaxed (migration) | Full linter set | N/A     |

Linters currently disabled in kure pending migration:
- `exhaustive` — many switch statements need updating
- `errorlint` — error wrapping migration in progress

Target: enable all standard linters by Q2 2026.

## Repository Settings

Settings (labels, rulesets, branch protection, merge policy) for all go-kure repos are managed
centrally by this repo's `settings.yml` workflow, driven by `scripts/github-settings.sh`. The
source of truth is `governance/repository-settings-policy.yaml`; per-repo overrides (e.g. kure's
`has_discussions`, kure/launcher's merge-queue ruleset override) live under that file's
`github_repos` section. Each key below is checked bidirectionally against policy by
`scripts/check-settings-doc.sh` in CI — a key here with no policy match, or vice versa, fails the
build.

Four repositories are governed: `.github`, `kure`, `launcher` and `go-kure.github.io`.
The Pages content repository is governed for settings and labels but is deliberately
outside `main-protection`: its default branch is written directly by the `kure` and
`launcher` docs-deploy workflows and by its own sitemap job, and it runs none of the
status checks that ruleset requires.

Another organization can run `scripts/github-settings.sh` unchanged against its own files
("thin consumer"): check out this repository, then set `GITHUB_ORG`, `GITHUB_REPOS_DEFAULT`
(the consumer's full governed set — policy `repos:` scopes are validated against it),
`LABELS_FILE` and `POLICY_FILE` in the environment. `GITHUB_REPOS` still narrows a single
run. The script's `--help` lists all five variables. This repository's own `settings.yml`
sets none of them.

Before anything is audited or applied, the script checks both files, a consumer's included,
against closed schemas: `governance/repository-settings-policy.schema.json` and
`standards/labels.schema.json`. They are standard draft-07 JSON Schema, checked by
`scripts/lib/json-schema.sh` (jq, so no further tool is needed). It checks the whole schema
before any data, so a keyword outside its subset or a malformed keyword value fails the run
even in a branch no data reaches, and it refuses NaN or Infinity in either file. A `pattern`
construct that jq would read differently from ECMA-262 (`\d`, `.`, inline flags and the like)
and a nested `$id` are schema errors too, and an integer value must be written as plain digits. Every object
refuses a key the script does not read, at every tier: the top level, `github_defaults`, each `github_repos`
override, `github_org`, each ruleset with its conditions and bypass actors, and each rule's
parameters. An exact lookup would miss a misspelled key and apply the default, or an incomplete
rule, in its place. Values are typed, and enums hold wherever `--apply` would act on a typo:
`security:` values must be `enabled` or `disabled`, or `unmanaged` in a `github_repos`
override ([Security](#security)), because the script would write any other value as
`disabled`, which for `dependabot_security_updates` is a live DELETE. `github_defaults` must
declare every repo setting and all five `security:` keys, because the audit skips a security key
no tier declares; a `github_repos` override may set any subset. The `actions:` block is optional,
but a `github_defaults` one must set all four of its keys, with `default_workflow_permissions`
`read` or `write` and `approval_policy` one of the three values the API accepts. The labels file must
hold a non-empty `labels` list whose entries carry a name, a description and a `#RRGGBB`
colour. What a schema cannot express is checked alongside: `github_repos` keys and every
`repos:` scope name governed repos, label names are unique, every governed repo keeps at
least one applicable label, and each bypass actor is one the rulesets API accepts (an
`actor_id` for `Integration`, `RepositoryRole`, `Team` and `User`; `pull_request` mode never
for a `DeployKey` and only on a branch ruleset). An empty labels file, or one scoped entirely away from a repo, is
refused rather than read as "delete every live label there". A field that needs validating is
added to the schema, whose key sets the test suite pins to the script's own registries.

A ruleset normally has a `github_defaults.rulesets` entry (optionally scoped to specific repos
via `repos:`, per-repo fields overridden under `github_repos.<repo>.rulesets`). It can also be
declared **repo-only**, entirely under `github_repos.<repo>.rulesets` with no
`github_defaults` counterpart — the usual target for pasting an `./scripts/github-settings.sh
--import` dump of an unmanaged live ruleset that's intentionally repo-specific rather than an
org-wide default. A repo-only ruleset applies solely to the repo(s) that declare it.

### Top-level settings

| Setting                            | Default               |
|-------------------------------------|-----------------------|
| `allow_rebase_merge`                | `true`                |
| `allow_squash_merge`                | `false`               |
| `allow_merge_commit`                | `false`               |
| `delete_branch_on_merge`            | `true`                |
| `allow_update_branch`               | `true`                |
| `has_wiki`                          | `false`               |
| `allow_auto_merge`                  | `true` (org-wide; kure/launcher still land via the merge queue) |
| `has_projects`                      | `true`                |
| `has_issues`                        | `true`                |
| `has_discussions`                   | `false` (kure: `true`) |
| `has_downloads`                     | `false`               |
| `is_template`                       | `false`               |
| `allow_forking`                     | `true`                |
| `web_commit_signoff_required`       | `false`               |
| `merge_commit_title`                | `MERGE_MESSAGE` (inert while `allow_merge_commit` is `false`) |
| `merge_commit_message`              | `PR_TITLE` (inert while `allow_merge_commit` is `false`) |
| `squash_merge_commit_title`         | `COMMIT_OR_PR_TITLE`  |
| `squash_merge_commit_message`       | `COMMIT_MESSAGES`     |

### Security

| Setting                                      | Default    |
|-----------------------------------------------|-----------|
| `security.secret_scanning`                    | `enabled` |
| `security.secret_scanning_push_protection`     | `enabled` |
| `security.dependabot_security_updates`         | `enabled` (overridden to `disabled` on `.github`, `kure`, `launcher`) |
| `security.private_vulnerability_reporting`     | `enabled` |
| `security.code_scanning`                       | `enabled` |

`private_vulnerability_reporting` and `code_scanning` do not sit in the repository GET the other
keys use, so the script reads each from its own endpoint: `private-vulnerability-reporting`
(`enabled`, written with PUT or DELETE) and `code-scanning/default-setup` (`state` is
`configured` for `enabled`, written with a PATCH of the state). The org's `SECURITY.md` sends reporters to the
private advisory form of `go-kure/.github`, which takes no report while the first is off. A
code scanning PATCH starts an analysis run and returns before it ends, so an audit right after an
apply can still read `disabled`. Code scanning here means the default setup only: a repository that
runs an advanced CodeQL workflow reads as disabled, so it needs a per-repository override of this
key to disabled with a one-line reason beside it, or an apply would fight its workflow. An endpoint the token cannot read, or one that answers with an empty body, an
`enabled` that is not `true` or `false`, or a `state` that is neither `configured` nor
`not-configured`, is reported as a failure
(drift in audit mode, a recorded failure with `--apply`, an incomplete `--import`), never read as
`disabled`.

A repository that is not offered one of these settings (a private repository on a plan without
it) sets that key to `unmanaged` in its `github_repos` override, with a one-line reason beside
it. Audit then prints `SKIP: security.<key> is not managed by policy` and counts neither drift
nor failure, `--apply` writes nothing for the key, and `--import` leaves it out without a
warning. All five keys take the value; `github_defaults` refuses it. Without it, the script
does not infer "not offered" from a 403 or 404.

```yaml
github_repos:
  example-private-repo:
    security:
      code_scanning: unmanaged  # private repository, plan does not offer it
```

`dependabot_security_updates` stays `enabled` by default for `go-kure.github.io`, the org's one
remaining Dependabot repo (see [Dependency Management](#dependency-management)) — it has no
`renovate.json` and no other source of vulnerability alerts. The three repos that extend the
shared Renovate preset override it to `disabled`: Renovate's `vulnerabilityAlerts` lane
(`osvVulnerabilityAlerts` + the `security` label of the `vulnerabilityAlerts` block) already covers them, proven duplicate by
go-kure/kure#742 (Dependabot) and go-kure/kure#743 (Renovate `[security]`) opening for the same
grpc bump within hours of each other.

### Actions permissions

Per-repository GitHub Actions permissions are opt-in: the policy may declare an `actions:` block
under `github_defaults`, under a `github_repos.<repo>` override, or both, resolved like
`security:` (the override wins, key by key). This policy declares no `github_defaults` block, so
the only repository Actions key it manages is `actions.approval_policy`, set by a per-repo
override on each governed repo (see the bullet below). Declaring a `github_defaults` block means
adding a `Setting | Default` table of its keys here, like the tables around it:
`scripts/check-settings-doc.sh` compares this section with that block in both directions. Four
keys are modeled:

- `actions.sha_pinning_required` (boolean): actions must be referenced by a full commit SHA,
  on `repos/{owner}/{repo}/actions/permissions`.
- `actions.default_workflow_permissions` (`read` or `write`): the default `GITHUB_TOKEN`
  permissions, on `repos/{owner}/{repo}/actions/permissions/workflow`.
- `actions.can_approve_pull_request_reviews` (boolean): whether workflows may approve pull
  requests, on the same workflow endpoint.
- `actions.approval_policy` (`first_time_contributors_new_to_github`, `first_time_contributors`
  or `all_external_contributors`): which outside contributors' fork pull requests need a
  maintainer's approval before their workflows run, on
  `repos/{owner}/{repo}/actions/permissions/fork-pr-contributor-approval`. This policy sets
  `all_external_contributors` on every governed repo and on the organization, so no outside
  contributor's workflow runs unapproved. It is declared as a per-repo override (one shared
  anchor in the policy file), not in a `github_defaults` block, because a defaults block must set
  every key. A repo added to `GITHUB_REPOS` therefore needs its own `actions` override.

A `github_defaults` `actions:` block must set all four keys; an override may set any subset. A
key no tier declares is not managed for that repo, and when a repo has none, no endpoint is
called. Audit and `--apply` compare each managed key against the live value and `--apply`
writes only an endpoint with a drifted key. The permissions write resends the live `enabled`
and `allowed_actions` unchanged, since that endpoint requires the first and would reset the
second; the workflow write resends the live value of a key that did not drift; the fork-PR
approval write carries its one key alone. An endpoint that
cannot be read (an error, or a response without the field that endpoint always returns) is a
failure in both modes, never a match: audit counts it as drift and apply exits 1 without writing
to it. `--import` prints the live value of each drifted managed key under `actions:`. The allowed
actions list (`allowed_actions`, `selected_actions`) and runner groups are not modeled per
repository. The organization-wide equivalents are under
[Organization Actions permissions](#organization-actions-permissions).

### Extra labels

A live label that `standards/labels.json` does not declare for a repository is reported as
`EXTRA`, unless the script handles it as the old name of a label it renames (`RENAME`, or
`DUPLICATE` when both names exist). `--apply` deletes an `EXTRA` label only when a read shows that no issue and no pull request carries
it; with issues switched off, pull requests are still counted. It keeps the label, with a
`SKIP` line, when one carries it, when the read fails or does not answer with a list, or when
the name holds a comma (the read cannot ask for such a name). Discussions are not counted, so a
label that only a Discussion carries is deleted.

### Rulesets (branch protection)

| Ruleset                                            | Enforcement | Scope             |
|-----------------------------------------------------|-------------|-------------------|
| `main-protection`                                    | `active`    | .github, kure, launcher |
| `release-protection`                                 | `active`    | kure, launcher only |
| `Code Quality Copilot review for default branch`      | `disabled`  | kure, launcher only |

`release-protection` covers every `release/*` branch with `main`'s rules, required checks and
release-bot bypass, but without a merge queue: GitHub refuses a wildcard branch pattern in a ruleset
that has one. The required checks are strict instead, so a backport PR must be up to date with its
release branch before it merges. They are not enforced when a branch is created
(`do_not_enforce_on_create`), so a maintainer can create a release branch by hand from a stable tag,
whose commit never carries the pull-request checks.

**Migrating from classic branch protection.** Classic protection left on a repo's default branch is
reported `LEGACY` when a policy ruleset covers that branch, and kept with a `SKIP` when none does.
That `SKIP` is neither drift nor a failure, in either mode: the policy asks for nothing on the
branch, so the run's exit status does not change. For a `LEGACY` branch, `--apply` deletes it only when a live, active branch ruleset with a protective rule covers the
default branch, read after the rulesets are reconciled. The deciding fact is that coverage, not
the outcome of any one write: a failed update can leave an older ruleset that still covers the
branch, and then classic protection is still deleted. When no live ruleset covers it (a create
failed, the ruleset is disabled, or the re-read fails), classic protection is kept and the apply
run exits 1, so the branch is never left with neither. A default branch that cannot be read is a
failure in both modes: nothing is probed or deleted on a guessed branch; audit counts it as drift
and exits 1 (`--report-only` warns and exits 0, as for any drift), and apply exits 1.

## Organization Settings

Organization-level settings (`orgs/go-kure`) are managed separately from the per-repo settings
above, and only when `scripts/github-settings.sh` is run with `--org` — every other invocation
(`--all`, a single repo, the daily `settings.yml` run) never touches these and never needs a token
with the `admin:org` scope. Source of truth is the `github_org:` block in
`governance/repository-settings-policy.yaml`, which has no per-repo override tier (an organization
has no per-repo variants). Each key below is checked bidirectionally against policy by
`scripts/check-settings-doc.sh` in CI, same as the repository tables above.

Four settings are audit-only: readable via `GET /orgs/{org}` but not writable via
`PATCH /orgs/{org}`, so `--org --apply` reports drift on them but never attempts to fix it — marked
below.

**Organization-level rulesets are not modeled.** `GET /orgs/go-kure/rulesets` returns HTTP 403
"Upgrade to GitHub Team to enable this feature" — a billing-tier limit, not a token scope. Nothing
in this script reads or writes them.

### Organization settings

| Setting                                                          | Default  |
|-------------------------------------------------------------------|----------|
| `default_repository_permission`                                   | `read`   |
| `members_can_create_repositories`                                  | `true`   |
| `members_can_create_public_repositories`                           | `true`   |
| `members_can_create_private_repositories`                          | `true`   |
| `members_can_create_internal_repositories`                         | `false`  |
| `members_can_fork_private_repositories`                            | `false`  |
| `members_can_delete_repositories`                                  | `true`   |
| `members_can_change_repo_visibility`                               | `true`   |
| `members_can_delete_issues`                                        | `false`  |
| `members_can_invite_outside_collaborators`                         | `true`   |
| `members_can_create_pages`                                         | `true`   |
| `members_can_create_public_pages`                                  | `true`   |
| `members_can_create_private_pages`                                 | `true`   |
| `members_can_create_teams`                                         | `true`   |
| `has_organization_projects`                                        | `true`   |
| `has_repository_projects`                                          | `true`   |
| `readers_can_create_discussions`                                   | `true`   |
| `members_can_view_dependency_insights`                             | `true`   |
| `display_commenter_full_name_setting_enabled`                      | `false`  |
| `deploy_keys_enabled_for_repositories`                             | `false`  |
| `web_commit_signoff_required`                                      | `false`  |
| `dependabot_alerts_enabled_for_new_repositories`                   | `false`  |
| `dependabot_security_updates_enabled_for_new_repositories`         | `false`  |
| `dependency_graph_enabled_for_new_repositories`                    | `false`  |
| `secret_scanning_enabled_for_new_repositories`                     | `false`  |
| `secret_scanning_push_protection_enabled_for_new_repositories`     | `false`  |
| `secret_scanning_push_protection_custom_link_enabled`              | `false`  |
| `secret_scanning_validity_checks_enabled`                          | `false`  |
| `two_factor_requirement_enabled` (audit-only)                      | `true`   |
| `advanced_security_enabled_for_new_repositories` (audit-only)      | `false`  |
| `default_repository_branch` (audit-only)                           | `main`   |
| `members_allowed_repository_creation_type` (audit-only, deprecated by GitHub) | `all` |

The eight `*_enabled_for_new_repositories` defaults are recorded as `false` above because that is
live reality today — a repo added to `GITHUB_REPOS` inherits repo-level policy regardless, but any
other new repo in the org starts with these off. Tightening them is a deliberate follow-up change,
not something the initial `github_org:` block did.

### Organization Actions permissions

| Setting                                | Default |
|-----------------------------------------|---------|
| `actions.enabled_repositories`           | `all`   |
| `actions.allowed_actions`                | `all`   |
| `actions.sha_pinning_required`           | `true`  |
| `actions.default_workflow_permissions`   | `read`  |
| `actions.can_approve_pull_request_reviews` | `false` |
| `actions.approval_policy`                | `all_external_contributors` |

## PR CI Health

Its own workflow, `pr-ci-health.yml` (`scripts/pr-ci-health.sh`), separate from the settings
audit above: settings drift and PR/CI health are different failure classes, and a red run of one
must not read as the other. It runs daily at 06:00 UTC and on `workflow_dispatch`, queries every repo in `GITHUB_REPOS` for open,
non-draft PRs via GraphQL, and fails (posting a table to the step summary) if any PR's combined
`statusCheckRollup` is `FAILURE` or `ERROR` — a red run here is meant to be the notification itself,
there is no separate alerting path. It only reads; it never comments, labels, or otherwise touches
a PR.

It also lists open, non-draft PRs whose head commit has **no checks at all** (a null
`statusCheckRollup`) as a separate `no_checks` section — in the job log as a `WARNING:` line, in the
step summary as its own table, and in `pr-ci-health-report.json` next to `failing` and
`query_errors`. This section never turns the job red: a PR opened seconds ago legitimately has no
checks yet. It exists because a workflow that never triggered — for example a `pull_request`
`branches:` filter that skipped a stacked PR (go-kure/.github#175) — otherwise shows no failure
anywhere. A `PENDING` or `EXPECTED` rollup means something did report, so it is not listed.

Three things it deliberately does not do. The first is a scope choice; the other two are missing
because there is no verified mechanism to key on yet, not because they were judged unimportant:

- **No drafts.** Drafts are excluded from both the failing and the no-checks lists: a draft is
  declared work in progress, so red or missing checks there are expected. The cost is that a draft
  whose workflow never triggered is not reported either.
- **No "on hold via the Dependency Dashboard" exclusion.** Renovate has no distinct, API-visible
  state for a PR it is deliberately holding back — such a PR simply doesn't exist as an open PR
  yet, so nothing here needs to special-case it. If Renovate-authored PRs turn out to be a real
  source of noise once this has run for a while, that is the evidence to design a targeted
  exclusion from, not a guess made up front.
- **No pagination.** Only the first 100 open PRs per repo are scanned; a repo that exceeds that gets
  a warning in the step summary rather than a silent truncation.

## Release Process

| Aspect       | kure                    | launcher                | .github |
|--------------|-------------------------|-------------------------|---------|
| Releases     | GitHub releases         | GitHub releases         | N/A     |
| Tool         | GoReleaser + git-cliff  | GoReleaser + git-cliff  | N/A     |
| Changelog    | `CHANGELOG.md` + cliff  | `CHANGELOG.md` + cliff  | N/A     |
| Version tags | `vX.Y.Z`                | `vX.Y.Z`                | N/A     |
| Branches     | `main` + `release/vX.Y` | `main` + `release/vX.Y` | N/A     |

Both repos release through one manual workflow, **Release** (the shared
`release.yml`, running the canonical `scripts/release/release.sh` of this
repository); **Release / Publish** then runs by itself on the tag it pushes.
[`standards/release-process.md`](../standards/release-process.md) is the release
guide: which option to pick, release branches, and what to do when a release
fails. It is written for both repos at once and vendored unchanged into each
one's docs site.

The Test job of **Release / Publish** restores the Go build cache that the CI test jobs of
`kure` and `launcher` save on `main`. It does not use the cache of `setup-go`, which only held the
downloaded modules and never held compiled test packages. The restore tries the exact key, then
the key up to the `go.mod` and `go.sum` hash, then any build cache for the same Go version. The
job never saves a cache, so only `main` writes it. A miss builds and tests cold, and the job limit
of 75 minutes covers that. The cache server keeps an entry for 7 days after its last use, so a tag
pushed after a long quiet period also runs cold.
`scripts/test/release-publish-build-cache-test.sh` asserts that the whole Test job is exactly
as written (setup-go with its cache off, this restore, the test run), with no other cache step and no top-level `env` in the workflow.

## What Stays the Same

The following standards apply identically to kure and launcher (not applicable to `.github`):

- Agentic file structure (`.claude/CLAUDE.md`, `AGENTS.md`)
- `mise.toml` configuration (Go version, golangci-lint version)
- Go coding standards (error handling via `pkg/errors`, import grouping)
- Testing patterns (table-driven tests, race-detector enabled)
- Documentation structure (README per package, AGENTS.md, DEVELOPMENT.md)

`.github` follows only the agentic-file requirement.

## Documentation Sync (MUST)

Documentation MUST stay in sync with the code it describes, enforced in CI. This is
the go-kure canon of the shared documentation-sync standard.

1. **Same PR.** Any code change updates, in the same PR, every doc that describes
   it: the package `README.md`, affected guides, the docs site (`site/content` and
   generated mounts), and root docs (`docs/`).
2. **Removals repoint everything.** Removing or renaming a package or symbol
   removes or repoints every reference — reverse-mapping tables, mount scripts, site
   nav, cross-doc links. A 404 in the published site is a CI failure.
3. **Single normative source.** Each repo with a docs site declares its code↔docs
   mapping in one `docs-map.yaml`. The AGENTS.md reverse-mapping table, the site
   mount configuration, and the navigation are generated from or validated against
   it — never hand-maintained as the authority. The reference implementation and
   schema live in [`go-kure/kure`](https://github.com/go-kure/kure) at
   `site/docs-map.yaml` + `site/scripts/`.
4. **Links resolve.** All internal/intra-repo links MUST resolve in rendered output.
5. **API change touches its docs.** A change to a mapped package's source MUST touch
   its mapped `README.md`/guide(s) in the same PR, unless a maintainer applies the
   escape hatch. A narrower, code-level exemption also exists for a single line inside
   a machine-generated file — see the Enforcement table below.

### `docs-map.yaml` schema

```yaml
repo_type: go-library          # go-library | go-service | docs-only
docs_only: false               # true for docs/governance repos (no package coverage)
code_roots: [pkg]              # dirs scanned for public packages (omit when docs_only)
packages:                      # every public package appears exactly once
  - path: pkg/example
    readme: pkg/example/README.md
    guides: [guides/library-usage]
    mount: {target: api-reference/example.md, title: Example, weight: 70, group: Resource Operations, desc: One-liner}
  - path: pkg/internalish
    readme: pkg/internalish/README.md
    mounted: false
    reason: Why this is intentionally unpublished.
extra_mounts:
  - {source: docs/quickstart.md, target: getting-started/quickstart.md, title: Quickstart, weight: 10}
review_mappings:
  # Enforced by Layer 3 (check-doc-gate.sh): requires BOTH `change` (a repo-root-
  # relative glob) and `docs` (a list of repo-root-relative paths, not display text).
  # If any changed file matches `change`, at least one path in `docs` must also
  # change in the same PR.
  - change: "scripts/gen-versions-toml.sh"
    docs: [guides/dependency-updates.md]
  # Display-only row: `reference`/scalar `guides` (with no `docs` list) render in the
  # generated reverse-mapping table but are NOT enforced — Layer 3 skips any entry
  # missing the `change`+`docs` pair above. Use this for links a human should follow
  # up on but that don't map to one specific doc file.
  - {change: "`.github/workflows/`", reference: "—", guides: "`contributing/github-workflows`"}
```

### Enforcement

| Layer | What | Blocking |
|-------|------|----------|
| 1 — Links | Link-check the **rendered** site (build first, then check published output) | Yes (internal) |
| 2 — Structure | [`check-doc-sync.sh`](../scripts/check-doc-sync.sh) validates map ↔ filesystem ↔ generated tables | Yes |
| 3 — Change-gate | Mapped-package source change requires its mapped doc to change | Yes |
| 4 — Prose | Agent/human review that prose reflects code | No (advisory) |

Layers 1–3 guarantee links resolve, structure is consistent, and docs are touched;
they cannot verify prose accuracy (Layer 4). **Escape hatch (Layer 3):** a
maintainer-restricted `docs-skip` PR label, not a self-applied commit trailer.

**Generated-line exemption (Layer 3, narrower).** A line inside a file carrying Go's
standard `// Code generated ... DO NOT EDIT.` header
([go.dev/s/generatedcode](https://go.dev/s/generatedcode)) is exempt from the package
gate when every line a diff touches already existed, already marked
`// doc-gate:trivial`, in the base revision, **and** the edit changes only the
value, not the declaration itself — e.g. a version const whose value is
propagated automatically from an upstream pin with no human documentation decision
behind the change. A hunk that inserts a brand-new line has no old side to check and
is never exempt this way, however the new line is marked; the same is true of a
brand-new generated file, whose only hunk is always an insertion, and of a pure
deletion, which has no new side to check. Renaming or otherwise changing the
identity of an already-marked declaration is exempt from neither this nor either
of the insertion/deletion cases — a 1:1 line swap that changes what a marked
constant is called still carries a real documentation decision, even though the
old and new line counts match and both lines are marked. The marker is
trusted only inside a file carrying that header, and only for the lines a
diff actually touched. The header itself is a textual convention, not a verified
fact — a PR author can add it to hand-written source — so unlike the `docs-skip`
label this is not an unforgeable maintainer action; what it buys instead is that
faking it still costs one full doc-gate PR (the base-side check below rejects a
line's first marking, same as for a genuinely generated file), and the header's
appearance on a previously-ordinary file is a visible, diffable event a reviewer
can catch, not a silent one. See `trivial_change()` in
[`check-doc-gate.sh`](../scripts/check-doc-gate.sh) for the exact mechanics.

**Generated-row exemption (Layer 3, marker-free).** The marker form above assumes a
`const X = "value"` declaration and cannot apply to a Go struct-literal table row —
there is no top-level `=` to compare, so any value change fails the whole line even
when it is pure provenance churn (e.g. a Renovate version bump propagated into every
row's `ModuleVersion` field). For a file carrying the generated-code header, a 1:1
row replacement is exempt with no marker at all when every difference between the
old and new line is confined to a **declared provenance field** (`ModuleVersion` is
the only one today) and that field's value is a quoted string appearing exactly once
on the line. Anything else different on the line — a renamed `Kind`, a flipped
`Namespaced`, or any other field — fails the row, same as an unmarked line would; a
row add or remove still fails the hunk-size guard before this check ever runs; and a
file missing the generated-code header is never eligible, exactly as for the marker
form. This path is independent of the marker form in both directions — it never
loosens the marker check, and a line that carries the marker but fails the marker
check is still offered to it, so adding the marker to a row can never make that
row stricter than the same row without it. The match is anchored to a struct-literal key position
(immediately preceded by `{` or `,`), so a longer field name
(`MinimumModuleVersion`) can't be mistaken for the declared field, and it only
runs against the CODE portion of the line — everything before the line's first
`//` or `/*`, whichever comes first — so neither a full-line comment nor a
comment trailing real code on the same line can supply a fake match. The
comment suffix itself is preserved verbatim into the compared value rather
than dropped, so a real row whose trailing comment changes independently of
its provenance value still fails the equality check, the same as any other
unrelated change on the line. This recognizer is regex-based, not a Go
parser: it doesn't track whether that
comment marker itself sits inside an open string literal (a false split there
only makes the check reject a row it should have accepted, never the reverse),
and it doesn't exclude a field-shaped string inside a string literal spanning
the whole match (e.g. a backtick raw string whose contents happen to read like
`{ModuleVersion: "..."}`), nor a multi-line `/* */` block comment wrapping a
row across two separate diff lines. No `PROVENANCE_FIELDS` entry is or has been
such a string in this org's generated tables; closing these residual gaps would
mean maintaining a second Go tokenizer for risks with no known instance, so
they are accepted rather than chased. See
`trivial_provenance_row()` in [`check-doc-gate.sh`](../scripts/check-doc-gate.sh)
for the exact mechanics, and `scripts/test/check-doc-gate-test.sh` for the fixture
coverage (both this path and regression coverage for the marker path).

`.github` (docs-only) runs only map validity, link checks, the agentic-file rule,
and the PR docs checkbox.

## No Downstream References (MUST)

go-kure repos are **upstream, open-source** projects. They MUST NOT name the **downstream,
closed-source** platform or its components in tracked source, docs, comments, tests, or
identifiers. Downstream consumers depend on go-kure; the reverse coupling must not leak.

**Forbidden terms** (case-insensitive, whole word):

- `crane`, `harbor`, `barge`, `rudder` — downstream platform components <!-- allow-term:crane allow-term:harbor allow-term:barge allow-term:rudder -->
- `wharf` / `wharf.zone` — the downstream platform and its label / DNS zone <!-- allow-term:wharf -->

Inside an identifier a term is also a hit when it forms a whole camelCase segment: the
capitalised term after a lowercase letter, a digit or `_`, and not followed by a lowercase
letter (`newTermClient`, `v2Term`, `Test_Term`, where `Term` stands for a forbidden term). It
is also a hit as the leading segment of an identifier: lower-case or capitalised before a
capital letter, a digit or `_`, upper-case before a digit or `_` (`termClient`, `TermClient`,
`TERM_HOST`).

**What to do with an existing reference:**

- **Incidental mention** (e.g. "so crane can validate") → reword to a generic role such as <!-- allow-term:crane -->
  "a downstream consumer" or "the downstream platform runtime".
- **Whole downstream-specific section** (a mapping, migration guide, or ownership table that
  documents the *downstream's* behaviour) → move it to the downstream repo; keep only the
  upstream contract, described abstractly.
- **Functional identifier** (an annotation key, label, registry host, or constant carrying a
  downstream name) → rename to the repo's own namespace (e.g. `launcher.gokure.dev/…`) and
  coordinate a lockstep change with any downstream repo that shares the literal.

**Escape hatch:** a term that is legitimate for an unrelated reason (e.g. the
`go-containerregistry` tool literally named `crane`, or this standard defining the term list) <!-- allow-term:crane -->
carries an `allow-term:<word>` pragma on the same line or an immediately adjacent line.

### Enforcement

The check is [`scripts/check-forbidden-terms.sh`](../scripts/check-forbidden-terms.sh), run in CI via
the shared [`check-forbidden-terms`](../.github/actions/check-forbidden-terms) composite action (a
vendored copy of the script may also exist for non-CI tooling such as release scripts):

| Mode | When | Blocking |
|------|------|----------|
| `--full-tree` | `pull_request` / `push` / `schedule` / `merge_group` — fails on any un-pragma'd hit | Yes |

**Scan parity (MUST):** CI MUST run the guard with `--full-tree` on **every** event, so a pull request
and the merge queue see identical results. A diff-scoped (`--diff`) check MUST NOT gate CI — it passes
a PR on pre-existing hits that the merge queue's `--full-tree` scan then rejects, diverging the two.
`--diff` remains a local/dev convenience only.

Scope, by path prefix: `docs/`, `site/content/`, `pkg/**`, `cmd/**`, `scripts/**`,
`.github/workflows/**`, `.github/actions/**`. Plus, by extension anywhere in the tree:
`**/*.md` and **every tracked `**/*.{json,yml,yaml,toml}`**. The guard script excludes itself.

The extension arm matters more than it looks. The scope used to be a path allowlist alone, and
`renovate/shared.json` — a root-level config file naming the downstream platform in six places —
matched none of its prefixes. The `forbidden-terms` job therefore ran, reported OK, and never
opened it, six times, in a public repository (go-kure/.github#79, fixed in #82). Matching by
extension means a new config file is in scope the moment it is added, rather than the next time
someone remembers to extend a prefix list.

The step-by-step remediation runbook — usable for a first sweep of any upstream repo — is in
[`docs/no-downstream-references.md`](no-downstream-references.md).

## Project Management

Planning runs on labels alone — see [`standards/labels.md`](../standards/labels.md). GitHub
Projects roadmaps were tried and retired 2026-08-27; the boards themselves are scheduled for
deletion after their field values are migrated to labels (see
[project board standard](project-board-standard.md) for status).

- [Project board standard](project-board-standard.md) — retired; kept as a dated status record

## Proposing Changes

To change go-kure-specific standards:

1. Open an issue in the affected repo (or here if it's an org-wide change)
2. Document the rationale and which repos are affected
3. Update this file and `governance/repository-settings-policy.yaml` as needed after agreement
