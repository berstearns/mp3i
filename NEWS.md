# NEWS — user-visible changes

## Unreleased (branch feature/search-signal-service)

- New decoupled service `services/music-search-svc/`: ranks the library
  (fzf provider, per-result provenance) and captures search signals into a
  personal JSONL dataset under `~/.local/share/music-search-svc/`
  (weak = "didn't find it" + live top-10 answer; strong = "this is the
  track I wanted"; success = "search worked, I picked this").
- New CLI verbs: `mp3i sig miss|want|hit|stats|export`.
- New `mp3i pick` keybindings (only when the service is installed):
  `Ctrl-X` miss, `Ctrl-W` want, `Ctrl-Y` success.
- New bridge `scripts/AUTO-sync-regressions.sh`: every ground-truth signal
  becomes a backtest scenario in `tests/search-regressions.tsv`.
- New `ranker-lab/` (branch `feature/ranker-lab`): fully decoupled offline
  benchmark suite for selecting the search/recommendation function —
  ranker registry (`fzf` baseline, `toknorm`, `tfidf3`), metrics
  (recall@1/@10, MRR, mean rank, coverage, latency), one-boundary ingest,
  winner rule, synthetic fixtures. Personal data stays gitignored.

## 0.1.0 — 2026-08-26 (first public release)

- Containerised MPD music stack: `mp3i` wrapper, `just` recipes, skel
  configs for mpd / ncmpcpp / beets, rmpc action keybinds (`mp3i-act`).
- Plaintext playlists with a derived sqlite index (`mp3i pl`).
- Interactive library picker over fzf (`mp3i pick`).
- Search-ranking backtest harness: `tests/search-regressions.tsv` +
  `scripts/AUTO-search-backtest.sh` (regression dataset of past search
  failures, replayed against `scripts/AUTO-search-func.sh`).
- Plan for the decoupled search-signal capture service:
  `docs/PLAN-search-signal-service.md`.
