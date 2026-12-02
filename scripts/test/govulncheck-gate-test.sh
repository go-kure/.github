#!/usr/bin/env bash
# govulncheck-gate-test.sh — fixture tests for scripts/govulncheck-gate.sh.
#
# The gate decides red vs green from two things: which findings count as
# reachable, and how the allowlist splits them. Both have sharp edges (grep
# exits 1 on no-match; an empty allowlist makes -Fxf match nothing and -Fxvf
# match everything; jq exits non-zero on malformed input and prints nothing,
# which reads as "clean" unless checked). A silent regression here turns the
# gate into a no-op that still prints a green line. A failed lookup (grep exit
# 2) is the same trap: `|| true` read it as "no match", so a broken allowlist
# lookup left nothing unallowed and the gate went green. A grep shim fails one
# named lookup at a time to prove each one now ends in exit 2.
#
# These tests invoke the script itself. A test that reimplemented the filter
# would stay green after the real gate was deleted, which is the specific
# failure this file exists to rule out.
#
# Usage: govulncheck-gate-test.sh [REPO_ROOT]

set -uo pipefail  # not -e: report every assertion, not just the first failure

ROOT="${1:-.}"
ROOT="$(cd "$ROOT" && pwd)"
GATE="$ROOT/scripts/govulncheck-gate.sh"

failures=0
pass_count=0

assert_rc() {
  local desc="$1" expected="$2" actual="$3"
  if [ "$expected" = "$actual" ]; then
    pass_count=$((pass_count + 1))
  else
    echo "FAIL: $desc — expected rc=$expected, got rc=$actual" >&2
    failures=$((failures + 1))
  fi
}

run_gate() {  # usage: run_gate <fixture-file> [allowlist] ; echoes the exit code
  bash "$GATE" "$1" "${2:-}" >/dev/null 2>&1
  echo $?
}

FIX="$(mktemp -d)"
trap 'rm -rf "$FIX"' EXIT

# A grep that fails (exit 2) when its arguments hold the flag word named in
# FAIL_LOOKUP, and is the real grep otherwise. The gate runs its two lookups
# as `grep -Fxf` (allowed) and `grep -Fxvf` (unallowed), so the flag word names
# the lookup. The real grep is resolved before PATH changes.
REAL_GREP="$(command -v grep)"
mkdir -p "$FIX/bin"
cat > "$FIX/bin/grep" <<'EOF'
#!/usr/bin/env bash
case " $* " in
  *" ${FAIL_LOOKUP:-__none__} "*) exit 2 ;;
esac
exec "$REAL_GREP" "$@"
EOF
chmod +x "$FIX/bin/grep"

run_gate_shim() {  # usage: run_gate_shim <fail-lookup-flag|""> <fixture-file> [allowlist] ; echoes the exit code, stderr to $FIX/err
  PATH="$FIX/bin:$PATH" REAL_GREP="$REAL_GREP" FAIL_LOOKUP="$1" \
    bash "$GATE" "$2" "${3:-}" >/dev/null 2>"$FIX/err"
  echo $?
}

assert_err_has() {
  local desc="$1" needle="$2"
  if grep -qF -- "$needle" "$FIX/err"; then
    pass_count=$((pass_count + 1))
  else
    echo "FAIL: $desc — stderr lacks '$needle'" >&2
    failures=$((failures + 1))
  fi
}

# Reachable: at least one trace frame names a function, so the vulnerable
# symbol is actually called.
cat > "$FIX/reachable.json" <<'EOF'
{"finding":{"osv":"GO-2026-0001","trace":[{"module":"m","function":"Vuln"}]}}
EOF

# Informational: the module is required but no vulnerable symbol is reached.
cat > "$FIX/informational.json" <<'EOF'
{"finding":{"osv":"GO-2026-0002","trace":[{"module":"m"}]}}
EOF

cat > "$FIX/both.json" <<'EOF'
{"finding":{"osv":"GO-2026-0001","trace":[{"module":"m","function":"Vuln"}]}}
{"finding":{"osv":"GO-2026-0002","trace":[{"module":"m"}]}}
EOF

# A scan that produced output but not valid JSON — a crashed or killed
# govulncheck, a runner OOM mid-write, a proxy error page. Must NOT be
# mistaken for "no findings".
printf '{"finding":{"osv":"GO-2026-0001","trace":[{"module' > "$FIX/truncated.json"

: > "$FIX/empty.json"

assert_rc "reachable + empty allowlist blocks"                1 "$(run_gate "$FIX/reachable.json")"
assert_rc "reachable + matching allowlist passes"             0 "$(run_gate "$FIX/reachable.json" "GO-2026-0001")"
assert_rc "informational-only never blocks"                   0 "$(run_gate "$FIX/informational.json")"
assert_rc "mixed: only the reachable one blocks"              1 "$(run_gate "$FIX/both.json")"
assert_rc "allowlist for an absent advisory masks nothing"    1 "$(run_gate "$FIX/reachable.json" "GO-2026-9999")"
assert_rc "multi-entry allowlist covering the finding passes" 0 "$(run_gate "$FIX/both.json" "GO-2026-0001 GO-2026-0002")"
assert_rc "truncated JSON is an error, not a clean result"    2 "$(run_gate "$FIX/truncated.json")"
assert_rc "empty report is an error, not a clean result"      2 "$(run_gate "$FIX/empty.json")"
assert_rc "missing report file is an error"                   2 "$(run_gate "$FIX/does-not-exist.json")"

# A failed lookup is no verdict. With the allowlist covering the only finding,
# a failed allowed-lookup used to leave nothing unallowed and read as clean; with
# no allowlist, a failed unallowed-lookup used to leave nothing unallowed too.
assert_rc "control: shim without a failing lookup changes nothing" 1 "$(run_gate_shim "" "$FIX/reachable.json")"
assert_rc "failed allowed-lookup is an error, not a clean result"  2 "$(run_gate_shim "-Fxf" "$FIX/reachable.json" "GO-2026-0001")"
assert_err_has "failed allowed-lookup names itself" "the allowed-advisory lookup"
assert_rc "failed unallowed-lookup is an error, not a clean result" 2 "$(run_gate_shim "-Fxvf" "$FIX/reachable.json")"
assert_err_has "failed unallowed-lookup names itself" "the unallowed-advisory lookup"

echo "passed: $pass_count, failed: $failures"
[ "$failures" -eq 0 ]
