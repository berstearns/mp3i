#!/usr/bin/env bash
# WHAT: The ONLY boundary between ranker-lab and the outside world. Builds
#       ranker-lab/data/cases.jsonl (gitignored) from the two ground-truth
#       sources: the backtest TSV and the search-signal dataset export.
#       Everything downstream (bench, rankers, reports) reads only lab files.
# WHY:  The lab must stay totally decoupled from the mp3i CLI and the
#       service's storage — data crosses into the lab through this one
#       explicit, replayable copy step, never by reaching into their dirs.
# INPUTS (all overridable):
#       $1 or default  ../tests/search-regressions.tsv
#       $2 or default  ../tests/library-snapshot.txt
#       music-search-svc on PATH (optional — skipped with a note if absent)
# OUTPUTS:
#       ranker-lab/data/cases.jsonl  + a copied library snapshot beside it
#       summary counts on stdout; exit 0 ok, 2 on missing inputs
# USAGE (combinatorial):
#       ranker-lab/bench/ingest.sh
#       ranker-lab/bench/ingest.sh my.tsv my-library.txt
# RE-RUN-SAFETY: rebuilds data/cases.jsonl from scratch each run (derived
#       file, dedup'd); never writes outside ranker-lab/data/.
set -euo pipefail

lab="$(cd "$(dirname "$0")/.." && pwd)"
repo="$(cd "$lab/.." && pwd)"
tsv="${1:-$repo/tests/search-regressions.tsv}"
lib="${2:-$repo/tests/library-snapshot.txt}"
SVC="${MP3I_SEARCH_SVC:-music-search-svc}"

[ -f "$tsv" ] || { echo "ingest: missing TSV: $tsv" >&2; exit 2; }
[ -f "$lib" ] || { echo "ingest: missing library: $lib (run the backtest --refresh)" >&2; exit 2; }

mkdir -p "$lab/data"
cp "$lib" "$lab/data/library.txt"

{
    # source 1: the backtest regression TSV (query, expected, max_rank, date, note)
    awk -F'\t' -v lib="$lab/data/library.txt" '
        /^[[:space:]]*(#|$)/ { next }
        { printf "{\"query\": %s, \"expected\": %s, \"library\": %s, \"source\": \"regressions\"}\n",
                 q($1), q($2), q(lib) }
        function q(s) { gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); return "\"" s "\"" }
    ' "$tsv"
    # source 2: ground-truth signals from the service dataset (same TSV shape)
    if command -v "$SVC" >/dev/null 2>&1; then
        "$SVC" dataset export --format regressions | awk -F'\t' -v lib="$lab/data/library.txt" '
            NF >= 2 {
                printf "{\"query\": %s, \"expected\": %s, \"library\": %s, \"source\": \"dataset\"}\n",
                       q($1), q($2), q(lib) }
            function q(s) { gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); return "\"" s "\"" }
        '
    else
        echo "ingest: note — $SVC not on PATH, dataset source skipped" >&2
    fi
} | python3 -c '
import json, sys
seen, out = set(), []
for line in sys.stdin:
    c = json.loads(line)
    key = (c["query"], c["expected"])
    if key in seen:
        continue
    seen.add(key)
    out.append(c)
print("\n".join(json.dumps(c, ensure_ascii=False) for c in out))
' > "$lab/data/cases.jsonl"

n="$(grep -c . "$lab/data/cases.jsonl" || true)"
echo "ingest: $n unique case(s) -> $lab/data/cases.jsonl (library: $(grep -c . "$lab/data/library.txt") tracks)"
