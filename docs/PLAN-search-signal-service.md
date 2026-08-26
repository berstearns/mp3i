# PLAN — Decoupled Search-Signal Service for mp3i

Status: **P0–P3 implemented** (2026-08-26, branch
`feature/search-signal-service`): service at
`services/music-search-svc/` (self-contained subproject inside this repo —
the decoupling contract still holds: mp3i calls it by executable name
only), thin client `mp3i sig` + pick keybindings, regression bridge
`scripts/AUTO-sync-regressions.sh`. P4–P5 remain open.
Date: 2026-08-26
Owner: the maintainer (decisions)

## 1. Intention (restated from the maintainer's request)

Add to the mp3i CLI a set of features to **explicitly capture "query
scenarios"**, building a **personal music-search dataset** for **later model
training**. Two signal types are collected:

1. **Weak signal** — `query` → "didn't find what I wanted" → record the
   **top-100 recommendations** with **detailed provenance annotation** (which
   entity/model recommended each of the top 100). At the moment of
   annotation, the user **answers the question themselves**:
   *"is my expected result in the top 10?"* (yes/no). It is a user-supplied
   label captured live — not a metric computed later.
2. **Strong signal** — `query` → "here is the music full path I wanted" →
   the same top-100 + provenance record, now with ground truth attached.
3. **Success signal** — the obvious happy path: `query` → the user selects
   a track and it WAS what they wanted. In v1 this is captured only when the
   user **explicitly presses a command** saying "this was a successful
   search" (no silent logging). A later phase plans **automatic/implicit
   collection** of this signal (opt-in), since it is by far the most
   abundant one.

Architectural constraint: the capture/ranking logic lives in a **decoupled
service that the CLI calls**. The music manager (`mp3i`) must **not own the
implementation** and must not hardcode the whole dimension of this software.

## 2. Architecture

```
┌─────────────┐   subprocess JSON (v1)      ┌──────────────────────────┐
│ mp3i (CLI)  │ ──────────────────────────► │ music-search-svc         │
│ thin client │   search / feedback / stats │ (own repo, own lifecycle)│
└─────────────┘                             │  - provider registry     │
      │ fzf keybindings                     │  - provenance stamping   │
      │ (Ctrl-X miss, Ctrl-W want)          │  - dataset store (JSONL) │
      └── passes search_id only             │  - spool by search_id    │
                                            └──────────────────────────┘
```

- **Service**: standalone project, proposed `~/p/music-search-svc` (own repo,
  own versioning, own tests). Owns providers, ranking, dataset, provenance.
- **mp3i**: thin client. Calls the service executable, renders results, wires
  fzf keybindings. Never touches dataset files, never contains ranking logic.
- **Transport v1 = subprocess with JSON on stdout.** The JSON shapes are
  transport-agnostic: the same schemas can be served over localhost HTTP later
  (P4+) without changing a single field. Recommended because it avoids daemon
  lifecycle management (ports, systemd units, startup races) while the schema
  is still evolving.

## 3. Service contract (v1)

### 3.1 `music-search-svc search --query Q [--k 100] [--library FILE]`

Runs every registered provider, merges, returns ranked top-k. Response
(stdout, JSON):

```json
{
  "schema_version": 1,
  "search_id": "sr-20260826-144800-a1b2c3",
  "ts": "2026-08-26T14:48:00Z",
  "query": "be that guy",
  "k": 100,
  "library_sha256": "…",
  "library_size": 2162,
  "results": [
    {
      "rank": 1,
      "path": "be-that-guy.mp3",
      "score": 0.97,
      "provider": {
        "entity": "fzf-filter",
        "model": "fzf",
        "version": "0.72.0",
        "params": "--filter (defaults)"
      }
    }
  ],
  "merge_strategy": "single-provider"
}
```

- **Provenance is per-result**: with one provider it is uniform; with a later
  ensemble each of the 100 lines says *who* recommended it (and
  `merge_strategy` says how ties/unions were resolved).
- The full response is **spooled** under `data/spool/<search_id>.json` so a
  later `feedback` call can join query + top-100 without re-running the
  search (re-running would break provenance if the library changed).

### 3.2 `music-search-svc feedback …`

Weak signal (didn't find it). The user answers the top-10 question at
capture time; the flag is required (interactive prompt if omitted on a TTY):

```
music-search-svc feedback --search-id ID --signal weak \
    --in-top10 yes|no [--note '…']
```

Strong signal (ground truth):

```
music-search-svc feedback --search-id ID --signal strong \
    --expected 'full/path/of/wanted/track.mp3' [--note '…']
```

Success signal (search worked from the start; the selected track is the
answer):

```
music-search-svc feedback --search-id ID --signal success \
    --selected 'full/path/of/picked/track.mp3' [--note '…']
```

Behavior: load the spooled search, attach the label(s), append ONE line to
the dataset (JSONL, append-only), echo a summary. `in_top10` provenance
differs by signal type:
- **weak** → `in_top10` is the user's live yes/no answer
  (`in_top10_source: "user"`);
- **strong** → `expected_rank` (null if absent from top-k) and `in_top10`
  are computed from `--expected` (`in_top10_source: "computed"`);
- **success** → `selected_path` is the picked track; `expected_rank` and
  `in_top10` are computed from it (`in_top10_source: "computed"`). A `--query`/`--expected` direct form (no prior `search`) runs the
search first, then labels it — one-shot capture from the shell.

### 3.3 `music-search-svc dataset stats|export`

- `stats`: counts per signal type, in_top10 hit-rate, recall@10, MRR over
  strong signals, provider versions seen.
- `export --format jsonl|csv`: training-ready dump.

## 4. Dataset schema (JSONL, append-only)

One line per labeled scenario:

```json
{
  "schema_version": 1,
  "ts": "…",
  "search_id": "…",
  "query": "be that guy",
  "signal": "weak | strong | success",
  "expected_path": null,
  "selected_path": null,
  "expected_rank": null,
  "in_top10": false,
  "in_top10_source": "user | computed",
  "note": "typed with spaces, wanted the dashed file",
  "results": [ /* the full top-100 with per-result provenance */ ],
  "env": {
    "service_version": "0.1.0",
    "library_sha256": "…",
    "library_size": 2162
  }
}
```

Data-science rationale:
- Weak signals = **hard cases + candidate hard negatives** (the top-100 that
  did NOT satisfy), already carrying the user's live top-10 verdict. A later
  re-label pass can promote a weak line to strong (adding the exact path).
- Success signals = **abundant easy positives** (query, selected-doc pairs).
  They balance the dataset (weak/strong alone would over-represent hard
  cases) and later feed implicit-feedback training. Caveat to log with them:
  selection bias — the user can only pick what the ranker showed.
- The `in_top10` populations stay separable via `in_top10_source`:
  user-judged (weak) vs computed-from-ground-truth (strong, success) — never
  mix them in one metric without saying so.
- Strong signals = **(query, relevant-doc) pairs** → recall@10, MRR, and
  supervised training targets.
- `library_sha256` + `service_version` + per-result provider version make
  every line **reproducible and attributable** (no "which ranker produced
  this?" archaeology later).

## 5. mp3i integration (thin client)

- New verbs (names TBD by the maintainer):
  - `mp3i sig miss 'query' ['note']` → one-shot weak capture.
  - `mp3i sig want 'query' 'full/path.mp3'` → one-shot strong capture.
- Inside `mp3i pick` (fzf keybindings, both optional and explicit — no
  silent auto-capture in v1):
  - `Ctrl-X` = "this search failed me" → weak signal for the current query;
    the CLI then asks one live question: *"is your expected result in the
    top 10? [y/n]"* and passes the answer as `--in-top10`.
  - `Ctrl-W` = "the highlighted track is what I wanted" → strong signal.
  - `Ctrl-Y` = "this search was successful" → success signal for the current
    query + the selected track (explicit press in v1; implicit auto-capture
    on Enter is planned for a later phase, opt-in, see P5).
- mp3i's only knowledge of the service: the executable name and the
  `search_id` it passes back. Guard: if the service is absent, pick works
  exactly as today (capture is additive, never blocking).

### 5.1 How the CLI calls the service (illustrative sketch, not final code)

The whole client surface inside `mp3i` is ~20 lines. One env-overridable
executable name, one availability check, three verbs:

```sh
# -- thin client, top of mp3i ------------------------------------------
SVC="${MP3I_SEARCH_SVC:-music-search-svc}"       # the ONLY coupling point
svc_ok() { command -v "$SVC" >/dev/null 2>&1; }

# -- new subcommand: mp3i sig ------------------------------------------
sig)
    shift
    svc_ok || { echo "mp3i: search service absent — nothing captured" >&2; exit 0; }
    case "$1" in
        # weak: one-shot form — service re-runs the search, spools top-100
        # + provenance, attaches the user's live top-10 answer
        miss) "$SVC" feedback --query "$2" --signal weak   --in-top10 "$3" ;;
        want) "$SVC" feedback --query "$2" --signal strong --expected "$3" ;;
        hit)  "$SVC" feedback --query "$2" --signal success --selected "$3" ;;
        *)    echo "mp3i sig: miss|want|hit" >&2; exit 2 ;;
    esac
    exit $? ;;
```

Inside `pick`, the keybindings are added ONLY when the service exists —
fzf's `{q}` placeholder is the current query, `{}` the highlighted track:

```sh
binds=()
if svc_ok; then
    binds+=( --bind "ctrl-x:execute(printf 'expected in top 10? [y/n] ' >/dev/tty; \
                     read -r a </dev/tty; mp3i sig miss {q} \"\$a\")" )
    binds+=( --bind "ctrl-w:execute(mp3i sig want {q} {})" )
    binds+=( --bind "ctrl-y:execute(mp3i sig hit  {q} {})" )
fi
fzf --multi --reverse --height=90% --prompt='tracks> ' "${binds[@]}" …
```

Decoupling, made visible: service absent → `binds` stays empty → `pick`
is byte-for-byte today's behavior. mp3i never parses results, never
touches the dataset, never knows provider names.

Two-step form (used from P4 on, when mp3i renders service-ranked results
instead of piping the raw library into fzf):

```sh
resp="$("$SVC" search --query "$q" --k 100)"          # JSON on stdout
sid="$(jq -r .search_id <<<"$resp")"                  # keep the id
jq -r '.results[].path' <<<"$resp" | fzf …            # display
"$SVC" feedback --search-id "$sid" --signal success --selected "$picked"
```

Call sequence (v1, one-shot):

```
user            mp3i (client)                music-search-svc
 |  Ctrl-Y in pick  |                                |
 |------------------>|  sig hit "<query>" "<path>"   |
 |                   |------------------------------>| re-run search (same
 |                   |                               | library) → top-100 +
 |                   |                               | provenance → spool
 |                   |                               | → append JSONL line
 |                   |<------------------------------| summary on stdout
 |<------------------|  "logged: success, rank=1"    |
```

## 6. Bridge to the existing backtest

Every **strong** and **success** signal is automatically also a regression
scenario:
`(query, expected_path, max_rank=10)` — the service (or a small exporter)
appends/refreshes `tests/search-regressions.tsv` entries from the dataset.
The training dataset and the non-regression set are the same data, one
source of truth.

## 7. Phases

| Phase | Deliverable | Watch-it-fail check |
|---|---|---|
| P0 | This contract + schemas frozen | schema review by the maintainer |
| P1 | Service skeleton, single provider (`fzf --filter`), `search`+`feedback`+`stats`, self-test | feedback on unknown search_id must error; weak feedback without `--in-top10` on a non-TTY must error; fake expected must yield in_top10=false |
| P2 | mp3i thin-client verbs + pick keybindings | service absent → pick unaffected |
| P3 | Backtest bridge (strong → regressions.tsv) | injected failing strong signal turns backtest red |
| P4 | Ensemble providers, HTTP transport if needed, first training experiments | per-provider provenance visibly differs |
| P5 | **Implicit success capture** (opt-in): every confirmed pick in `mp3i pick` auto-logs a success signal, no keypress needed | disabling the opt-in flag must stop all auto-logging; explicit and implicit lines carry a `capture_mode` marker |

## 8. Non-goals / guards

- No ranking logic inside `mp3i` — ever (that is the decoupling contract).
- Dataset is append-only; corrections are new lines, not edits.
- No silent capture in v1: every logged scenario is an explicit user
  gesture. Implicit success capture arrives only in P5, opt-in, and stamps
  its lines `capture_mode: "implicit"` so they remain distinguishable.
- Service failures must never break playback/pick UX.

## 9. Open decisions for the maintainer

1. Service name + location (`~/p/music-search-svc` proposed).
2. Transport v1: subprocess-JSON (recommended) vs HTTP daemon from day one.
3. Verb naming on the CLI (`mp3i sig …` vs `mp3i log-search …`).
4. Should `Ctrl-W` strong capture also queue/play the track (double action)?
