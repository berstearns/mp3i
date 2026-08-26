#!/usr/bin/env bash
# WHAT: Bridge from the search-signal dataset to the backtest harness (plan
#       P3). Pulls every ground-truth signal (strong/success) out of
#       music-search-svc and appends the ones not yet present to
#       tests/search-regressions.tsv, so each real "this is the track I
#       wanted" automatically becomes a permanent non-regression scenario.
# WHY:  One source of truth: the training dataset and the regression set
#       must not drift apart, and nobody remembers to copy lines by hand.
# INPUTS:
#       music-search-svc on PATH (dataset in its own XDG data dir)
#       tests/search-regressions.tsv (existing scenarios, for dedup)
# OUTPUTS:
#       appended TSV lines (query, expected, max_rank=10, date, note);
#       a summary count on stdout. Exit 0 always on success, 2 on setup error.
# USAGE (combinatorial):
#       scripts/AUTO-sync-regressions.sh          # append new scenarios
#       scripts/AUTO-sync-regressions.sh --dry    # show what would be added
# RE-RUN-SAFETY: idempotent — dedups on (query, expected); re-running adds
#       nothing new. Append-only; never rewrites existing lines.
set -euo pipefail

here="$(cd "$(dirname "$0")/.." && pwd)"
tsv="$here/tests/search-regressions.tsv"
SVC="${MP3I_SEARCH_SVC:-music-search-svc}"

command -v "$SVC" >/dev/null 2>&1 || { echo "sync: $SVC not on PATH" >&2; exit 2; }
[ -f "$tsv" ] || { echo "sync: missing $tsv" >&2; exit 2; }

dry=0
[ "${1:-}" = "--dry" ] && dry=1

added=0 skipped=0
while IFS=$'\t' read -r query expected max_rank date note; do
    [ -z "$query" ] && continue
    if awk -F'\t' -v q="$query" -v e="$expected" \
           '$1 == q && $2 == e { found=1; exit } END { exit !found }' "$tsv"; then
        skipped=$((skipped+1))
        continue
    fi
    if [ "$dry" -eq 1 ]; then
        printf 'would add: %s\t%s\t%s\t%s\t%s\n' "$query" "$expected" "$max_rank" "$date" "$note"
    else
        printf '%s\t%s\t%s\t%s\t%s\n' "$query" "$expected" "$max_rank" "$date" "$note" >>"$tsv"
    fi
    added=$((added+1))
done < <("$SVC" dataset export --format regressions)

echo "sync: $added new scenario(s), $skipped already present -> $tsv"
