#!/usr/bin/env bash
# WHAT: Self-test for music-search-svc against a synthetic fixture library.
#       Covers the v1 contract: search ranking + spool, all three feedback
#       signals, validation errors (watch-it-fail cases), stats and exports.
# WHY:  The service guards a training dataset; a silent contract break would
#       poison every later model. Each check here CAN fail and one section
#       deliberately exercises the failure paths.
# INPUTS:  none (uses tests/fixture-library.txt; isolated data dir in mktemp)
# OUTPUTS: PASS/FAIL per check on stdout; exit 0 only if all pass
# USAGE (combinatorial):
#       services/music-search-svc/tests/run-tests.sh
#       MUSIC_SEARCH_SVC_DATA=/elsewhere services/music-search-svc/tests/run-tests.sh  # env is overridden anyway
# RE-RUN-SAFETY: fully isolated — writes only under a fresh mktemp dir,
#       removed on exit. Safe to re-run infinitely.
set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
svc="$here/../music-search-svc"
lib="$here/fixture-library.txt"

export MUSIC_SEARCH_SVC_DATA="$(mktemp -d)"
trap 'rm -rf "$MUSIC_SEARCH_SVC_DATA"' EXIT

pass=0 fail=0
ok()   { echo "PASS  $1"; pass=$((pass+1)); }
bad()  { echo "FAIL  $1"; fail=$((fail+1)); }
check() { # check DESC CMD... (expects exit 0)
    local desc="$1"; shift
    if "$@" >/dev/null 2>&1; then ok "$desc"; else bad "$desc"; fi
}
check_fails() { # the watch-it-fail half: command MUST exit non-zero
    local desc="$1"; shift
    if "$@" >/dev/null 2>&1; then bad "$desc (should have failed!)"; else ok "$desc"; fi
}

command -v jq >/dev/null || { echo "run-tests: jq required" >&2; exit 2; }
command -v python3 >/dev/null || { echo "run-tests: python3 required" >&2; exit 2; }

# --- search ------------------------------------------------------------------
resp="$("$svc" search --query 'be that guy' --library "$lib")" || bad "search exits 0"
[ "$(jq -r '.results[0].path' <<<"$resp")" = "be-that-guy.mp3" ] \
    && ok "search: expected track ranks 1" || bad "search: expected track ranks 1"
[ "$(jq -r '.results[0].provider.entity' <<<"$resp")" = "fzf-filter" ] \
    && ok "search: per-result provenance present" || bad "search: per-result provenance present"
[ "$(jq -r '.library_size' <<<"$resp")" = "10" ] \
    && ok "search: library_size correct" || bad "search: library_size correct"
sid="$(jq -r '.search_id' <<<"$resp")"
[ -f "$MUSIC_SEARCH_SVC_DATA/spool/$sid.json" ] \
    && ok "search: response spooled by search_id" || bad "search: response spooled"
"$svc" search --query 'zz-no-such-track-zz' --library "$lib" >/dev/null 2>&1
[ $? -eq 1 ] && ok "search: no match exits 1" || bad "search: no match exits 1"
k2="$("$svc" search --query 'mp3' --library "$lib" --k 3 | jq '.results | length')"
[ "$k2" = "3" ] && ok "search: --k caps results" || bad "search: --k caps results"

# --- feedback: three signals -------------------------------------------------
w="$("$svc" feedback --search-id "$sid" --signal weak --in-top10 no --note t1)" \
    && ok "feedback weak: accepted" || bad "feedback weak: accepted"
[ "$(jq -r '.in_top10_source' <<<"$w")" = "user" ] \
    && ok "feedback weak: in_top10_source=user" || bad "feedback weak: source=user"

s="$("$svc" feedback --search-id "$sid" --signal strong --expected 'be-that-guy.mp3')" \
    && ok "feedback strong: accepted" || bad "feedback strong: accepted"
[ "$(jq -r '.expected_rank' <<<"$s")" = "1" ] && [ "$(jq -r '.in_top10' <<<"$s")" = "true" ] \
    && ok "feedback strong: rank computed (1, top10)" || bad "feedback strong: rank computed"

fake="$("$svc" feedback --search-id "$sid" --signal strong --expected 'not/in/results.mp3')"
[ "$(jq -r '.in_top10' <<<"$fake")" = "false" ] && [ "$(jq -r '.expected_rank' <<<"$fake")" = "null" ] \
    && ok "feedback strong: absent expected -> in_top10=false, rank=null" \
    || bad "feedback strong: absent expected handling"

os="$("$svc" feedback --query 'blue morning' --library "$lib" --signal success --selected 'jazz/blue-morning.mp3')" \
    && ok "feedback success one-shot: accepted" || bad "feedback success one-shot"
[ "$(jq -r '.in_top10_source' <<<"$os")" = "computed" ] \
    && ok "feedback success: in_top10_source=computed" || bad "feedback success: source"

# --- validation errors (these MUST fail) -------------------------------------
check_fails "feedback: unknown search_id rejected" \
    "$svc" feedback --search-id sr-00000000-000000-ffffff --signal weak --in-top10 yes
check_fails "feedback weak: missing --in-top10 on non-TTY rejected" \
    bash -c "'$svc' feedback --search-id '$sid' --signal weak </dev/null"
check_fails "feedback strong: missing --expected rejected" \
    "$svc" feedback --search-id "$sid" --signal strong
check_fails "feedback success: missing --selected rejected" \
    "$svc" feedback --search-id "$sid" --signal success
check_fails "feedback weak: --expected not allowed" \
    "$svc" feedback --search-id "$sid" --signal weak --in-top10 yes --expected x
check_fails "search: empty library rejected" \
    bash -c "'$svc' search --query x --library <(true)"

# --- dataset -----------------------------------------------------------------
n="$(wc -l < "$MUSIC_SEARCH_SVC_DATA/dataset.jsonl")"
[ "$n" = "4" ] && ok "dataset: append-only, 4 labels -> 4 lines" \
               || bad "dataset: expected 4 lines, got $n"
st="$("$svc" dataset stats)"
[ "$(jq -r '.by_signal.strong' <<<"$st")" = "2" ] && [ "$(jq -r '.by_signal.weak' <<<"$st")" = "1" ] \
    && ok "dataset stats: per-signal counts" || bad "dataset stats: per-signal counts"
[ "$(jq -r '.recall_at_10' <<<"$st")" != "null" ] \
    && ok "dataset stats: recall@10 present" || bad "dataset stats: recall@10"

reg="$("$svc" dataset export --format regressions)"
[ "$(grep -c . <<<"$reg")" = "3" ] \
    && ok "export regressions: only ground-truth signals (3 lines, weak excluded)" \
    || bad "export regressions: expected 3 lines, got $(grep -c . <<<"$reg")"
grep -q $'be that guy\tbe-that-guy.mp3\t10\t' <<<"$reg" \
    && ok "export regressions: TSV columns match backtest format" \
    || bad "export regressions: TSV columns"
"$svc" dataset export --format csv | head -1 | grep -q '^ts,search_id,query' \
    && ok "export csv: header present" || bad "export csv: header"

echo "---"
echo "run-tests: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
