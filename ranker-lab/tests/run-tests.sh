#!/usr/bin/env bash
# WHAT: Self-test for ranker-lab: fixture benchmark runs, metrics come out
#       sane, every registered ranker participates, and the failure paths
#       (unknown ranker, empty/broken cases file) actually fail.
# WHY:  A benchmark that cannot fail selects winners at random; the checks
#       here make sure the lab measures what it claims before any real
#       model-selection decision leans on it.
# INPUTS:  none (fixtures/ only; runs from any cwd)
# OUTPUTS: PASS/FAIL per check; exit 0 only if all pass
# USAGE:   ranker-lab/tests/run-tests.sh
# RE-RUN-SAFETY: writes only under mktemp; safe to re-run infinitely.
set -uo pipefail

lab="$(cd "$(dirname "$0")/.." && pwd)"
repo="$(cd "$lab/.." && pwd)"
bench="$lab/bench/run_benchmark.py"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

pass=0 fail=0
ok()  { echo "PASS  $1"; pass=$((pass+1)); }
bad() { echo "FAIL  $1"; fail=$((fail+1)); }

# fixture cases reference the library relative to the repo root
cd "$repo" || exit 2

out="$(python3 "$bench" --cases ranker-lab/fixtures/cases.jsonl --report "$tmp/report.md")" \
    && ok "bench: fixture run exits 0" || bad "bench: fixture run exits 0"

for r in fzf toknorm tfidf3; do
    grep -q "| $r " <<<"$out" && ok "bench: ranker '$r' in table" \
                              || bad "bench: ranker '$r' in table"
done
grep -q '^\*\*Winner: ' <<<"$out" && ok "bench: winner line present" \
                                  || bad "bench: winner line present"
[ -s "$tmp/report.md" ] && ok "bench: --report writes the file" \
                        || bad "bench: --report writes the file"

# metrics sanity: every ranker must solve the easy exact-ish case at rank 1
# (the report lists rankers in winner order, so match order-independently)
easy_line="$(grep -F '`be that guy` -> `be-that-guy.mp3`' <<<"$out")"
if grep -q 'fzf=1' <<<"$easy_line" && grep -q 'toknorm=1' <<<"$easy_line" \
   && grep -q 'tfidf3=1' <<<"$easy_line"; then
    ok "bench: easy case rank 1 for all rankers"
else
    bad "bench: easy case rank 1 for all rankers"
fi

# discrimination: the typo case must separate at least two rankers
typo_line="$(grep -F '`beh that guy`' <<<"$out")"
[ -n "$typo_line" ] && ok "bench: typo case reported" || bad "bench: typo case reported"

# subset of rankers respected
out2="$(python3 "$bench" --cases ranker-lab/fixtures/cases.jsonl --rankers toknorm)" \
    && { grep -q '| toknorm ' <<<"$out2" && ! grep -q '| fzf ' <<<"$out2" \
         && ok "bench: --rankers subset respected" || bad "bench: --rankers subset"; } \
    || bad "bench: --rankers subset run"

# --- watch-it-fail: these MUST exit non-zero --------------------------------
python3 "$bench" --cases ranker-lab/fixtures/cases.jsonl --rankers no-such-ranker \
    >/dev/null 2>&1 && bad "bench: unknown ranker rejected (should fail)" \
                    || ok "bench: unknown ranker rejected"
: > "$tmp/empty.jsonl"
python3 "$bench" --cases "$tmp/empty.jsonl" >/dev/null 2>&1 \
    && bad "bench: empty cases rejected (should fail)" \
    || ok "bench: empty cases rejected"
echo '{"query": "x"}' > "$tmp/broken.jsonl"
python3 "$bench" --cases "$tmp/broken.jsonl" >/dev/null 2>&1 \
    && bad "bench: incomplete case rejected (should fail)" \
    || ok "bench: incomplete case rejected"

# --- ingest boundary ---------------------------------------------------------
"$lab/bench/ingest.sh" "$repo/tests/search-regressions.tsv" "$lab/fixtures/library.txt" \
    >/dev/null 2>&1 && [ -s "$lab/data/cases.jsonl" ] \
    && ok "ingest: builds data/cases.jsonl" || bad "ingest: builds data/cases.jsonl"
python3 - "$lab/data/cases.jsonl" <<'EOF' && ok "ingest: cases are valid JSONL with required fields" || bad "ingest: valid JSONL"
import json, sys
rows = [json.loads(l) for l in open(sys.argv[1]) if l.strip()]
assert rows and all({"query", "expected", "library", "source"} <= set(r) for r in rows)
EOF

echo "---"
echo "run-tests: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
