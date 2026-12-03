#!/usr/bin/env bash
# state.sh — REVIEW_INCOMPLETE / REVIEW_DEGRADED persistence for
# pr-review-threads.sh.
#
# A shell variable set inside a `$(...)` subshell (e.g. the output of a curl
# helper) never reaches the parent shell. Every write path in this action runs
# inside such subshells, so both severities are tracked as files instead —
# the only thing that reliably crosses subshell boundaries in bash.
#
# Two severities, both additive (go-kure/.github#98): REVIEW_INCOMPLETE keeps
# its pre-existing meaning and stays fatal by default (the exit gate at
# pr-review-threads.sh's tail fails closed on it) — only call sites explicitly
# moved to prt_mark_degraded below become non-fatal. REVIEW_DEGRADED means
# something in the run didn't fully succeed but the rest of the review still
# produced a usable result; the run still exits 0, with the reasons rendered
# into $GITHUB_STEP_SUMMARY as a warning rather than an error. Never
# dual-mark the same event with both — see pr-review-threads.sh's absence-loop
# reconciliation comment (around its `incomplete_now` check) for why that
# would defeat the point of moving an event to degraded.
#
# Source after setting PRT_STATE_DIR (a mktemp -d, one per run) and calling
# prt_state_init.

set -uo pipefail

# prt_log MSG — operator-facing progress on stderr. stdout is reserved for
# GitHub workflow commands (::error::), which must not be interleaved with
# free text.
prt_log() { printf 'prt: %s\n' "$*" >&2; }

# prt_annotation_escape TEXT — escapes a string for use inside a GitHub
# workflow command (`::error::...`). Order matters: '%' must be escaped
# FIRST, then CR, then LF — escaping '%' last would double-escape the '%25'
# produced by the CR/LF substitutions themselves.
prt_annotation_escape() {
  local s="$1"
  s="${s//%/%25}"
  s="${s//$'\r'/%0D}"
  s="${s//$'\n'/%0A}"
  printf '%s' "$s"
}

prt_state_init() {
  local dir="$1"
  PRT_INCOMPLETE_FILE="$dir/review_incomplete"
  PRT_DEGRADED_FILE="$dir/review_degraded"
  if ! : > "$PRT_INCOMPLETE_FILE"; then
    # Fail loud here rather than leaving PRT_INCOMPLETE_FILE pointed at a file
    # that doesn't exist yet: prt_mark_incomplete's own append later would
    # likely also fail and catch this (its `>>` creates-on-append too), but
    # only IF something later actually calls it — a run with zero real
    # problems would otherwise report clean success with its own incomplete-
    # state bookkeeping silently never established (codex round 1 finding,
    # go-kure/.github#60/#61).
    echo "FATAL: prt_state_init: could not create $PRT_INCOMPLETE_FILE (disk full? permissions?) — REVIEW_INCOMPLETE tracking cannot start" >&2
    exit 1
  fi
  if ! : > "$PRT_DEGRADED_FILE"; then
    # Same fail-loud reasoning as PRT_INCOMPLETE_FILE above, mirrored for the
    # degraded-severity file (go-kure/.github#98).
    echo "FATAL: prt_state_init: could not create $PRT_DEGRADED_FILE (disk full? permissions?) — REVIEW_DEGRADED tracking cannot start" >&2
    exit 1
  fi
}

# prt_mark_incomplete REASON — idempotent; safe to call from any subshell.
# Fail-closed on the append itself: if the reason can't be recorded, the
# file-based prt_is_incomplete check later would stay blind to it (the
# incomplete-file would be empty even though something is actually wrong),
# so an append failure aborts the run immediately via `exit 1` rather than
# silently continuing as if nothing happened — the same "stderr says one
# thing, exit code says another" shape dot-github#61 exists to close, just
# relocated one level down into this function's own bookkeeping.
#
# `exit`, not `return`: almost every call site is a bare top-level statement
# or the RHS of a top-level `||`, where `exit 1` terminates the whole run
# immediately. The one documented exception is diff.sh's truncation-path
# call, which runs inside prt_split_diff — itself invoked inside a $(...)
# command substitution (pr-review-threads.sh) — where `exit 1` collapses
# only that subshell; the caller-side split_rc check and prt_split_diff's
# own write_failed/return 1 contract are what close that gap, not a
# `return` here.
prt_mark_incomplete() {
  local reason="$1"
  [ -n "${PRT_INCOMPLETE_FILE:-}" ] || { echo "ERROR: prt_state_init not called" >&2; return 1; }
  if printf '%s\n' "$reason" >> "$PRT_INCOMPLETE_FILE"; then
    printf 'REVIEW_INCOMPLETE: %s\n' "$reason" >&2
  else
    echo "FATAL: failed to record REVIEW_INCOMPLETE reason (state tracking itself is broken): $reason" >&2
    exit 1
  fi
}

prt_is_incomplete() {
  [ -n "${PRT_INCOMPLETE_FILE:-}" ] || return 1
  [ -s "$PRT_INCOMPLETE_FILE" ]
}

prt_incomplete_reasons() {
  [ -n "${PRT_INCOMPLETE_FILE:-}" ] || return 0
  cat "$PRT_INCOMPLETE_FILE" 2>/dev/null || true
}

# prt_mark_degraded REASON — mirrors prt_mark_incomplete exactly (same
# idempotent-append, same fail-closed-on-append-failure contract) but for the
# non-fatal severity (go-kure/.github#98): the exit gate at the tail of
# pr-review-threads.sh checks prt_is_incomplete only, so a degraded-only run
# still exits 0. prt_mark_incomplete keeps its own current meaning and stays
# fatal by default — only call sites explicitly moved to this function
# become non-fatal; everything else in this file is unchanged.
prt_mark_degraded() {
  local reason="$1"
  [ -n "${PRT_DEGRADED_FILE:-}" ] || { echo "ERROR: prt_state_init not called" >&2; return 1; }
  if printf '%s\n' "$reason" >> "$PRT_DEGRADED_FILE"; then
    printf 'REVIEW_DEGRADED: %s\n' "$reason" >&2
  else
    echo "FATAL: failed to record REVIEW_DEGRADED reason (state tracking itself is broken): $reason" >&2
    exit 1
  fi
}

prt_is_degraded() {
  [ -n "${PRT_DEGRADED_FILE:-}" ] || return 1
  [ -s "$PRT_DEGRADED_FILE" ]
}

prt_degraded_reasons() {
  [ -n "${PRT_DEGRADED_FILE:-}" ] || return 0
  cat "$PRT_DEGRADED_FILE" 2>/dev/null || true
}

# prt_report_degraded_annotations — emits the stderr recap and GitHub
# ::warning annotations for every recorded degraded reason; a no-op when none
# are recorded. Factored out (go-kure/.github#101 F8) so every exit path
# surfaces degraded reasons identically: before this, the three early fatal
# `exit 1` sites in pr-review-threads.sh (inventory failure, cap-evaluation
# failure) and the tail's own REVIEW_INCOMPLETE exit only wrote degraded
# reasons into the job summary via prt_render_summary — they returned before
# ever reaching the tail's degraded block, so a run that recorded both an
# incomplete AND a degraded reason silently dropped the degraded stderr
# recap and ::warning annotations, even though the same run's job summary
# still carried them. prt_report_degraded_annotations itself is defined
# below, after prt_handle_freshness_rc/prt_all_degraded_are_stale — those two
# were inserted between this docstring and its function by a later round
# (go-kure/.github#99); this note exists so the separator above stays visible
# and the two docstrings are never read as describing the same function.

# prt_handle_freshness_rc RC CONTEXT — routes a non-zero return from
# gh.sh's prt_freshness_check (1|2) or prt_gh_rest_fresh (1|2|3) to the
# correct severity (go-kure/.github#99). CONTEXT is a short human-readable
# description of what was being attempted (e.g. "fp=$fp: create",
# "advisory comment") — this function appends the routing reason to it, so
# callers should not also append their own "stale head SHA" text.
#
# RC 1 (genuinely-stale head, gh.sh:107-135's docstring): prt_mark_degraded,
# not prt_mark_incomplete. Safe ONLY because a superseding run for the new
# head SHA is guaranteed to be queued (`.github/workflows/pr-review.yml`'s
# `cancel-in-progress: false`) — every reason string used here contains the
# literal substring "stale head SHA (run superseded)" so the tail-of-script
# exit gate can recognize a run whose ONLY degraded reasons are this kind
# and give it the distinct "Stale run" log line instead of the generic
# REVIEW_DEGRADED warning recap. Do not change that substring without also
# updating the tail gate's match.
#
# RC 2 (PR read failed / malformed response) and RC 3 (freshness passed but
# the write itself failed) both stay fatal via prt_mark_incomplete — neither
# means "a newer run will redo this."
#
# NOT a universal drop-in for every freshness check in pr-review-threads.sh:
# the "safe because superseded" argument for rc=1 requires the check to gate
# the SAME action a successor would recompute from scratch. Three call sites
# (REPLY_RESOLVE/REPLY_UNRESOLVE's post-mutation reply gate, and the absence-
# loop's REPLY_RESOLVE reply gate) run this check only to decide whether to
# post an explanatory reply AFTER the resolve/unresolve mutation already
# committed. A successor's decision table sees the thread already mutated
# and computes NONE, so it will not redo the skipped reply — call
# prt_mark_incomplete directly at those three sites instead, never this
# function (codex round-2 confirm finding, go-kure/.github#99).
prt_handle_freshness_rc() {
  local rc="$1" context="$2"
  case "$rc" in
    1) prt_mark_degraded "${context}: stale head SHA (run superseded), write skipped" ;;
    2) prt_mark_incomplete "${context}: PR read failed, or returned a missing/malformed .head.sha, write skipped" ;;
    3) prt_mark_incomplete "${context}: write failed after a fresh head SHA check" ;;
    *) prt_mark_incomplete "${context}: freshness routing returned unexpected status '${rc}'" ;;
  esac
}

# prt_handle_informational_freshness_rc RC CONTEXT — the partial-review
# comment's variant of prt_handle_freshness_rc above (go-kure/.github#151).
# That comment is informational: it only mirrors onto the PR page what
# REVIEW_DEGRADED already records, so a failure around it must never turn
# an otherwise successful review red. RC 1 routes exactly as above (same
# "stale head SHA (run superseded)" reason, so a stale run still takes the
# quiet tail exit). Every other status — 2 (PR read failed / malformed
# .head.sha), 3 (the write failed after a fresh check) or anything
# unexpected — skips the write and records a REVIEW_DEGRADED reason instead
# of REVIEW_INCOMPLETE. None of these reasons contains the stale substring,
# so prt_all_degraded_are_stale still tells them apart. Use it only for
# writes whose loss leaves the review result itself intact; every other
# freshness call site keeps prt_handle_freshness_rc.
prt_handle_informational_freshness_rc() {
  local rc="$1" context="$2"
  case "$rc" in
    1) prt_handle_freshness_rc 1 "$context" ;;
    2) prt_mark_degraded "${context}: PR read failed, or returned a missing/malformed .head.sha, informational write skipped" ;;
    3) prt_mark_degraded "${context}: informational write failed after a fresh head SHA check" ;;
    *) prt_mark_degraded "${context}: freshness routing returned unexpected status '${rc}', informational write skipped" ;;
  esac
}

# prt_all_degraded_are_stale — true if REVIEW_DEGRADED has at least one
# reason recorded AND every single one of them is a prt_handle_freshness_rc
# RC-1 staleness reason (go-kure/.github#99). Used by the tail exit gate to
# distinguish "this run's only problem was a superseded head SHA" (log the
# quiet "Stale run" message, matching meta/ci-templates/mr-review.yml's
# GitLab behavior) from "degraded for other/mixed reasons too" (the existing
# generic REVIEW_DEGRADED warning recap already covers that case).
prt_all_degraded_are_stale() {
  prt_is_degraded || return 1
  ! grep -qv 'stale head SHA (run superseded)' < <(prt_degraded_reasons)
}

# prt_resolve_review_parse_failures TOTAL_CHUNKS [REASON...]
#
# go-kure/.github#107: called once after the review loop closes, with every
# chunk's review-parse failure reason (transport fault on either attempt, or
# invalid JSON surviving salvage+retry) collected during the loop rather
# than marked inline. go-kure/.github#95 extends this same collection to a
# shape-valid response whose .findings was rejected after its own retry
# (prt_normalize_findings rc=1, finding.sh) — previously excluded from this
# deferred decision and marked fatal unconditionally at its own call site;
# now routed here identically, since both share the same "nothing usable
# came out of this chunk" outcome. The decision genuinely can't be made
# until every chunk has been attempted: a chunk failing early doesn't yet
# know whether a later chunk will succeed.
#
# Fatal (prt_mark_incomplete) only when every chunk that ran failed this
# way — nothing was reviewed at all, mirroring the downstream platform's
# equivalent job's own "no chunk produced structured output" fatal exit for
# the identical condition. Degraded (prt_mark_degraded) when at least one
# OTHER chunk completed review+normalize with usable output (rc=0 clean, or
# rc=2 partial-drop — parseable-but-rejected-after-retry, rc=1, is itself
# one of the collected failures, not a success) — that same job's tolerance
# for a partial chunk failure ("a run where most chunks parsed is a partial
# review, not an absent one").
#
# The "review-parse-failed:" prefix on each degraded reason is load-bearing,
# mirroring go-kure/.github#98's "partial-drop" precedent for the identical
# dual-marking hazard: pr-review-threads.sh's absence loop greps
# prt_degraded_reasons for it to force incomplete_now=true, so a chunk that
# reviewed nothing doesn't let its findings' existing threads be read as
# absent this run and wrongly auto-resolved.
#
# A no-op when called with zero reasons (TOTAL_CHUNKS with no trailing args)
# — the common case, most runs have nothing to resolve here.
prt_resolve_review_parse_failures() {
  local total="$1"
  shift
  [ "$#" -eq 0 ] && return 0
  local reason
  if [ "$#" -ge "$total" ]; then
    for reason in "$@"; do
      prt_mark_incomplete "$reason"
    done
  else
    for reason in "$@"; do
      prt_mark_degraded "review-parse-failed: $reason"
    done
  fi
}

prt_report_degraded_annotations() {
  prt_is_degraded || return 0
  echo "WARNING: review degraded — some non-fatal issues occurred. Reasons:" >&2
  prt_degraded_reasons | sed 's/^/  - /' >&2
  prt_degraded_reasons | head -10 | while IFS= read -r r; do
    printf '::warning title=PR review threads degraded::%s\n' "$(prt_annotation_escape "$r")"
  done
}
