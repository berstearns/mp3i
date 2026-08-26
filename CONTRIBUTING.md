# Contributing to mp3i

Thanks for taking a look. The project is small on purpose; the bar for a
change is that it keeps the invariants below intact.

## Invariants (do not break these)

1. **One host contact surface.** The container touches exactly one shared
   folder (the music directory) plus the PipeWire socket. New state goes
   under `<music>/.mp3i/`, nowhere else.
2. **Audio files are never modified.** Cataloging is in place; every
   destructive beets capability ships disabled.
3. **Search ranking is regression-tested.** If you change how searching or
   ranking works (`scripts/AUTO-search-func.sh`, `mp3i pick`), run
   `scripts/AUTO-search-backtest.sh` — every scenario in
   `tests/search-regressions.tsv` must still pass. Add a scenario when you
   find a search that behaves badly.
4. **No ranking logic inside `mp3i`.** Search-signal capture and ranking
   belong to the decoupled service (see
   `docs/PLAN-search-signal-service.md`); the CLI only calls it.

## Dev loop

```sh
just build                       # build the image
./mp3i up && ./mp3i status       # smoke-check the daemon
scripts/AUTO-search-backtest.sh --refresh   # snapshot your library
scripts/AUTO-search-backtest.sh             # replay search regressions
bash -n mp3i bin/* entrypoint.sh            # syntax-check the shell code
```

## Style

- Shell: `bash`, `set -euo pipefail`, comments explain constraints the code
  cannot show. Match the density and voice of the surrounding code.
- Scripts that execute work carry the `AUTO-` prefix and a
  WHAT/WHY/INPUTS/OUTPUTS/USAGE/RE-RUN-SAFETY header.
- Commit messages: imperative subject, why-focused body. No attribution
  trailers of any kind.

## Privacy

Never commit personal data: `tests/library-snapshot.txt` (your real track
list) and `.envrc` (machine paths) are gitignored — keep it that way. Test
against the synthetic fixtures under `tests/fixtures/` where possible.

## License

GPL-3.0-or-later (see `COPYING`). By contributing you agree to license your
work under the same terms.
