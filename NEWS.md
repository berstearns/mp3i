# NEWS — user-visible changes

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
