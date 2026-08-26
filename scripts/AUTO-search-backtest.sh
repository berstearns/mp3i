#!/usr/bin/env bash
# WHAT: Backtest harness for `mp3i pick` search ranking. Replays every past
#       search failure recorded in tests/search-regressions.tsv against the
#       current implementation in scripts/AUTO-search-func.sh and reports
#       PASS/FAIL per scenario with the actual rank found.
# WHY:  "be that guy" (spaces) once failed to surface be-that-guy.mp3 first.
#       Each disappointing search gets appended to the dataset, so every new
#       search implementation is automatically tested against ALL past
#       failures — no regression can sneak back in unnoticed.
# INPUTS:
#       tests/search-regressions.tsv   — dataset: query, expected, max_rank, date, note
#       tests/library-snapshot.txt     — frozen track list (deterministic runs)
#       scripts/AUTO-search-func.sh    — the function under test
#       $1 (optional):
#         --refresh   re-snapshot the library from the running mp3i container
#                     before testing (needs docker + container up)
#         add QUERY EXPECTED [NOTE]    append a new failing scenario, then run
# OUTPUTS:
#       stdout — one line per scenario (PASS/FAIL + rank), summary line last
#       exit 0 = all scenarios pass, 1 = at least one FAIL, 2 = usage/setup error
# USAGE (combinatorial):
#       scripts/AUTO-search-backtest.sh
#       scripts/AUTO-search-backtest.sh --refresh
#       scripts/AUTO-search-backtest.sh add 'some query' 'the/right/track.mp3' 'what happened'
# RE-RUN-SAFETY: read-only except `--refresh` (rewrites the snapshot file) and
#       `add` (appends one dataset line). Safe to re-run infinitely.
set -euo pipefail

here="$(cd "$(dirname "$0")/.." && pwd)"
dataset="$here/tests/search-regressions.tsv"
snapshot="$here/tests/library-snapshot.txt"
func="$here/scripts/AUTO-search-func.sh"

[ -x "$func" ]    || { echo "backtest: missing or non-executable: $func" >&2; exit 2; }
[ -f "$dataset" ] || { echo "backtest: missing dataset: $dataset" >&2; exit 2; }

case "${1:-}" in
    --refresh)
        docker exec "${MP3I_CONTAINER:-mp3i}" mpc -h 127.0.0.1 -p 6600 listall > "$snapshot" \
            || { echo "backtest: snapshot refresh failed (container up?)" >&2; exit 2; }
        echo "snapshot refreshed: $(grep -c . "$snapshot") tracks"
        ;;
    add)
        q="${2:?usage: AUTO-search-backtest.sh add QUERY EXPECTED [NOTE]}"
        e="${3:?usage: AUTO-search-backtest.sh add QUERY EXPECTED [NOTE]}"
        grep -qxF "$e" "$snapshot" || echo "backtest: WARNING — '$e' not in snapshot (typo? stale snapshot?)" >&2
        printf '%s\t%s\t1\t%s\t%s\n' "$q" "$e" "$(date +%F)" "${4:-}" >> "$dataset"
        echo "added scenario: '$q' -> $e"
        ;;
    '') ;;
    *) echo "backtest: unknown argument: $1" >&2; exit 2 ;;
esac
[ -f "$snapshot" ] || { echo "backtest: missing snapshot — run with --refresh" >&2; exit 2; }

pass=0 fail=0
while IFS=$'\t' read -r query expected max_rank date note; do
    case "$query" in ''|'#'*) continue ;; esac
    max_rank="${max_rank:-1}"
    # rank = 1-based position of the expected track in the ranked output;
    # empty = the function never returned it at all.
    rank="$("$func" "$query" < "$snapshot" | grep -nxF "$expected" | head -1 | cut -d: -f1 || true)"
    if [ -n "$rank" ] && [ "$rank" -le "$max_rank" ]; then
        printf 'PASS  rank=%-4s (max %s)  %-30s -> %s\n' "$rank" "$max_rank" "'$query'" "$expected"
        pass=$((pass+1))
    else
        printf 'FAIL  rank=%-4s (max %s)  %-30s -> %s   [%s: %s]\n' \
               "${rank:-none}" "$max_rank" "'$query'" "$expected" "$date" "$note"
        fail=$((fail+1))
    fi
done < "$dataset"

echo "---"
echo "backtest: $pass passed, $fail failed ($(date '+%F %T'), func=$(basename "$func"))"
[ "$fail" -eq 0 ]
