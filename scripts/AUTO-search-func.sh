#!/usr/bin/env bash
# WHAT: The search function under iteration for `mp3i pick`. Reads the track
#       library on stdin, takes the user query as $1, prints matching tracks
#       on stdout, BEST MATCH FIRST. This file is the single unit you edit
#       when improving pick-mode matching.
# WHY:  `mp3i pick` inlines a bare `fzf` call, so ranking behavior could not
#       be regression-tested. Extracting the ranking into one function lets
#       AUTO-search-backtest.sh replay every past failure (tests/
#       search-regressions.tsv) against each new implementation.
# INPUTS:
#       $1     — the query string (may contain spaces, e.g. "be that guy")
#       stdin  — one track path per line (the library)
# OUTPUTS:
#       stdout — matching track paths, one per line, ranked best-first;
#                empty output = no match
#       exit 0 on match, 1 on no match (fzf --filter semantics)
# USAGE (combinatorial):
#       AUTO-search-func.sh 'be that guy'   < tests/library-snapshot.txt
#       AUTO-search-func.sh 'bonobo'        < tests/library-snapshot.txt | head
#       printf 'a.mp3\nb.mp3\n' | AUTO-search-func.sh 'a'
# RE-RUN-SAFETY: pure filter, no side effects, safe to re-run infinitely.
set -euo pipefail

query="${1:?usage: AUTO-search-func.sh QUERY < library}"

# ---- CURRENT IMPLEMENTATION (baseline = what `mp3i pick` does today) ----
# `fzf --filter` uses the exact same matcher+ranking as interactive fzf.
# Iterate HERE: e.g. normalize '-'/'_' vs space, add exact-match boosting,
# swap in another ranker... then run: scripts/AUTO-search-backtest.sh
exec fzf --filter="$query"
