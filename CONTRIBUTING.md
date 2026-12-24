# Contributing to go-kure

Thank you for your interest in contributing.

## Prerequisites

- Go 1.26+
- [mise](https://mise.jdx.dev) — tool version manager
- [gh CLI](https://cli.github.com) — GitHub operations

```bash
mise install
```

## Branch Naming

Use these prefixes: `feat/`, `fix/`, `docs/`, `chore/`

```bash
git checkout -b feat/my-feature main
```

## Commit Style

Follow [Conventional Commits](https://www.conventionalcommits.org/):

- `feat:` — new feature
- `fix:` — bug fix
- `docs:` — documentation only
- `chore:` — maintenance
- `build:` — build system changes
- `test:` — test additions or changes
- `ci:` — CI/CD changes

## Pull Request Requirements

- Rebase on `main` before opening a PR (no merge commits — linear history is enforced)
- CI must be green: `lint`, `test`, `build`, `rebase-check`
- A PR is rebased on `main` automatically only when it carries the `auto-rebase` label; add it to a PR that is about to merge with `gh pr edit <n> --add-label auto-rebase`
- All review conversations must be resolved before merge
- 0 approving reviews required, but feedback should be addressed

## Linear History

Rebase only — merge commits are rejected by branch protection. Use:

```bash
git pull --rebase
git rebase main
```

## Before you open a pull request

- Pick an issue that is open and that nobody works on. For anything bigger than a small repair, ask in the issue first.
  If there is no issue for such a change, open one. Use the issue templates:
  - **Bug Report** — for something that isn't working
  - **Feature Request** — for new features or enhancements
- Keep one pull request open at a time.
- Run `mise run test` and give the result in the pull request. If you cannot run it, say why.
- By opening a pull request you state that you may give us this work under the project's licence (`LICENSE`).

## Changes written with AI

You may use AI tools. We use them too. We ask three things:

1. Name the tool, and say what you checked yourself.
2. Make sure that you understand the change. We ask one question about it, and we expect an answer in your own words.
3. Do not send changes to the build, CI, dependencies, logins or permissions. Open an issue instead. We write such a change
   ourselves and give you credit for the idea.

We ask the same when a change looks automated and does not say so. If we get no answer in 14 days, we close the pull request. You
can open it again when you have time.

## How we review

A maintainer reads every change from outside: first its security, then whether it fits the design, is correct and tested, keeps
existing users working, and can be maintained by us. The checks start only after a maintainer allows them. A new push needs a new
look. We may ask for changes, or make the repair ourselves with credit to you.
