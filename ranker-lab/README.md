# ranker-lab — offline model selection for the music search

The data-science side of the search loop. Everything here is **totally
decoupled** from the mp3i CLI and from music-search-svc's storage: data
enters through one explicit ingest step, and the only thing that ever
leaves is a decision — *which ranking function should the service use*.

```
collect (mp3i sig / pick keys)          the product loop
        │
        ▼  ranker-lab/bench/ingest.sh   ← the ONLY boundary
data/cases.jsonl + data/library.txt     (gitignored, personal)
        │
        ▼  bench/run_benchmark.py
reports/… : recall@1, recall@10, MRR, mean rank, coverage, p50 latency
        │
        ▼  winner (rule: MRR → recall@10 → latency)
promote to a provider in services/music-search-svc
```

## Run it

```sh
ranker-lab/bench/ingest.sh                 # pull the current benchmark in
python3 ranker-lab/bench/run_benchmark.py \
    --cases ranker-lab/data/cases.jsonl \
    --report ranker-lab/reports/$(date +%F).md

# quick smoke on the committed synthetic fixture (no personal data):
python3 ranker-lab/bench/run_benchmark.py --cases ranker-lab/fixtures/cases.jsonl

ranker-lab/tests/run-tests.sh              # self-test (must stay green)
```

## Add a candidate ranker

1. Write `rank(query, library) -> ordered paths` in `rankers/registry.py`
   (or a new module) — pure function, best first.
2. Add one `REGISTRY` entry. The bench, metrics and report pick it up.
3. Run the benchmark; the report says how it compares against `fzf` (the
   baseline) and everything else, per metric and per case.

Current candidates:

| ranker | idea |
|---|---|
| `fzf` | baseline — exactly what `mp3i pick` does today |
| `toknorm` | separator-normalized token match (`-_./` ≡ space), phrase bonus |
| `tfidf3` | char-3gram TF-IDF cosine — the "potentially ML" slot; swap in embeddings later without touching the contract |

## Promotion path

The winner's contract (query + library in, ordered paths out) is exactly
music-search-svc's provider contract. Promoting = adding the function as a
provider there, bumping the service version, and re-running BOTH this
benchmark and the repo backtest (`scripts/AUTO-search-backtest.sh`) — the
regression set and this benchmark share their ground truth by design.

## Data hygiene

`data/` and `reports/` are gitignored (they contain your real queries and
track names). Only `fixtures/` (synthetic) is committed.
