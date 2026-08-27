# IDEATION — Hyper-granular play-event logging for the recommender

Status: IDEATION — nothing implemented. Companion to
`PLAN-search-signal-service.md` (search signals = what you *looked for*;
this doc = what you actually *played*, and *why it started playing*).

## 1. The core insight: two streams that must be joined

MPD knows **what** plays and **when** — but not **why**. The "why" (the
selection intent) exists only in the CLI/TUI at command time, then
evaporates. So the design is two append-only event streams plus a join:

```
INTENT stream (emitted by mp3i verbs, rmpc act keys)     "why it queued"
   mp3i pick Enter / Ctrl-A     → pick_enter {query, rank_picked}
   mp3i pl play X [-s]          → playlist_play {playlist, shuffled}
   mp3i play 'fuzzy' / dir      → fuzzy_play | dir_play
   mp3i act mp/mt/ma/mR/later   → act_verb {verb}
   mpc next/prev (manual)       → manual_skip | manual_prev

PLAY stream (watcher on MPD idle events)                 "what actually played"
   track_started  {path, queue_pos, ts}
   track_finished {listen_ratio = 1.0}
   track_skipped  {elapsed, duration, listen_ratio}
   track_replayed | paused | resumed | seeked
```

**Join rule:** every intent snapshots the queue it created/modified (a
"queue map": position → provenance). A `track_started` inherits the
provenance of its queue position. A start with no matching intent and no
map entry = `selection_mode: "unknown"` (never guess). Natural queue
advance = `playlist_continuation` / `queue_continuation` — inherited
provenance plus `continuation: true`.

## 2. Selection-mode taxonomy (the "why" vocabulary)

| selection_mode | carried context | evidence strength for the recommender |
|---|---|---|
| `pick_enter` | query, rank picked, n_candidates | **strongest positive** — deliberate search + choice; also feeds the search dataset as a success pair |
| `pick_append` | query, rank | strong positive |
| `playlist_play` | playlist name, shuffled | medium — deliberate container, not per-track |
| `playlist_continuation` | playlist, position | weak positive (inertia) |
| `dir_play` / `fuzzy_play` | argument text | medium |
| `act_verb` | mp/mt/ma/mR/later | `mt`/`mp` strong (wanted NOW); `later` = bookmark signal |
| `random_shuffle` | shuffle on | **exposure, not preference** — a play here is ~zero evidence; the *reaction* (skip/finish) is the signal |
| `manual_skip` | elapsed, ratio | **negative**, weighted by how fast the skip came |
| `unknown` | — | excluded from training, counted for coverage honesty |

Key data-science point — **propensity**: a track played because shuffle
chose it was *exposed*, not *chosen*. Counting raw plays would teach the
recommender the shuffle's taste, not yours. Every play event therefore
records its selection_mode so training can weight by inverse propensity
(deliberate pick ≫ playlist inertia ≫ shuffle exposure), and skips after
shuffle exposure become clean negatives.

## 3. Event schema (JSONL, append-only, same house style)

```json
{"schema_version": 1,
 "ts": "2026-08-27T10:12:03Z",
 "session_id": "up-20260827-093000",         // one per `mp3i up` lifetime
 "event": "track_started",
 "path": "rock/stone-cold-classic.mp3",
 "queue_pos": 4, "queue_len": 61,
 "selection_mode": "pick_enter",
 "selection_ctx": {"query": "stone classic", "rank_picked": 1,
                   "n_candidates": 12},
 "continuation": false,
 "player": {"shuffle": false, "consume": false, "repeat": false},
 "listen": null,                              // filled on finished/skipped:
                                              // {"elapsed": 41.2, "duration": 213.0,
                                              //  "ratio": 0.19}
 "env": {"logger_version": "0.1.0"}}
```

Storage: `~/.local/share/music-events-svc/events.jsonl` — append-only,
gitignored-by-location (never inside the repo), same privacy stance as the
search dataset. Derived aggregates are *views*, rebuilt from the log
(sqlite/parquet later); the JSONL is the source of truth. Note: mp3i's
existing `playlists.db` "play history" stays as-is — a coarse derived
index; the event log is the richer upstream.

## 4. Capture mechanics (decoupled, same pattern as sig)

- **New sibling service** `music-events-svc` (or a `events` subcommand
  grown on music-search-svc — decision point; sibling keeps each service
  one-purpose). CLI contract: `emit`, `watch`, `stats`, `export`.
- **Intent side**: each mp3i verb adds ONE line — `svc emit --mode … --ctx …`
  — behind the same `svc_ok` guard (service absent → zero behavior change).
  rmpc keys already funnel through `mp3i-act`, so one emit there covers
  the whole TUI.
- **Play side**: `mpc idleloop player` inside the container, piped to
  `svc watch` which computes started/finished/skipped + listen ratio from
  `mpc status` deltas. Opt-in: started by `mp3i up` only when the service
  is installed (or explicit `mp3i events up`).
- **Frequency views** (`svc stats`):
  - per track: plays, full plays, skips, skip-rate, last-played, replay count
  - per selection_mode: counts and share (how do I actually choose music?)
  - per (track × mode): the propensity table the recommender needs
  - per hour-of-day / day-of-week: context priors
  - co-play pairs (A→B within a session): sequence features

## 5. How this feeds the recommender

- `pick_enter` events double as **success signals** → auto-forward to
  music-search-svc feedback (one source of truth with the search dataset).
- Play/skip ratios = implicit labels for ranking *without* a query
  ("what to play next"), complementing the query→track dataset.
- Exposure-corrected counts = the base popularity prior.
- Co-play + time-of-day = the first context features for `ranker-lab`
  (a future `strat` can consume `events export` directly).

## 6. Honesty constraints (carried over from the house rules)

- Append-only; corrections are new events.
- No silent guessing: unmatched plays log `unknown`, and `stats` reports
  the unknown-rate (coverage of the join) — if it grows, the join is
  broken, not the taste.
- Every capture path needs a watch-it-fail test before its data is trusted.
- Personal data never enters the repo; fixtures are synthetic.

## 7. Suggested phases

| Phase | Deliverable |
|---|---|
| E0 | This ideation reviewed; sibling-service vs grown-subcommand decided |
| E1 | Intent emits in mp3i verbs + act dispatcher (no watcher yet) |
| E2 | Watcher: started/finished/skipped + listen ratio + queue-map join |
| E3 | `stats`/`export` views; pick_enter → search-dataset auto-forward |
| E4 | ranker-lab strat consuming event features (propensity-weighted) |
