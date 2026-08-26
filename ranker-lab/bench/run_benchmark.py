#!/usr/bin/env python3
"""run_benchmark.py — evaluate every registered ranker on the benchmark.

Input: a cases file (JSONL), one ground-truth scenario per line:

    {"query": "...", "expected": "path.mp3", "library": "path/to/library.txt",
     "source": "regressions|dataset|fixture"}

For each ranker in rankers/registry.py it computes, over all cases:

    recall@1    expected ranked first
    recall@10   expected in the top 10 (the product bar: `mp3i pick` shows ~10)
    mrr         mean reciprocal rank (0 when the expected path is absent)
    mean_rank   mean rank over found cases only
    coverage    expected returned at all (any rank)
    p50_ms      median per-query latency, milliseconds

and prints a ranked comparison table (markdown) plus a winner line.
Winner rule, in order: highest MRR -> highest recall@10 -> lowest p50_ms.

Usage:
    run_benchmark.py --cases FILE [--rankers fzf,toknorm] [--k 100]
                     [--report out.md]

Exit codes: 0 ok, 2 usage/data error.
"""

import argparse
import json
import statistics
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from rankers.registry import REGISTRY  # noqa: E402


def die(msg):
    print(f"run_benchmark: {msg}", file=sys.stderr)
    sys.exit(2)


def load_cases(path):
    try:
        lines = Path(path).read_text().splitlines()
    except OSError as e:
        die(f"cannot read cases file: {e}")
    cases = [json.loads(l) for l in lines if l.strip()]
    if not cases:
        die(f"no cases in {path}")
    for c in cases:
        for field in ("query", "expected", "library"):
            if field not in c:
                die(f"case missing '{field}': {c}")
    return cases


def evaluate(ranker_name, rank_fn, cases, libraries, k):
    ranks, latencies = [], []
    for c in cases:
        library = libraries[c["library"]]
        t0 = time.perf_counter()
        result = rank_fn(c["query"], library)[:k]
        latencies.append((time.perf_counter() - t0) * 1000)
        try:
            ranks.append(result.index(c["expected"]) + 1)
        except ValueError:
            ranks.append(None)
    found = [r for r in ranks if r is not None]
    n = len(ranks)
    return {
        "ranker": ranker_name,
        "cases": n,
        "recall@1": sum(1 for r in found if r == 1) / n,
        "recall@10": sum(1 for r in found if r <= 10) / n,
        "mrr": sum(1 / r for r in found) / n,
        "mean_rank": (sum(found) / len(found)) if found else None,
        "coverage": len(found) / n,
        "p50_ms": statistics.median(latencies),
        "per_case_rank": ranks,
    }


def fmt(v):
    if v is None:
        return "—"
    if isinstance(v, float):
        return f"{v:.3f}"
    return str(v)


def make_report(rows, cases, args):
    header = ["ranker", "cases", "recall@1", "recall@10", "mrr",
              "mean_rank", "coverage", "p50_ms"]
    out = []
    out.append(f"# Ranker benchmark — {datetime.now(timezone.utc):%Y-%m-%d %H:%M}Z")
    out.append("")
    srcs = sorted({c.get("source", "?") for c in cases})
    libs = sorted({c["library"] for c in cases})
    out.append(f"Cases: {len(cases)} (sources: {', '.join(srcs)}); "
               f"libraries: {', '.join(libs)}; k={args.k}. Baseline: fzf.")
    out.append("")
    out.append("| " + " | ".join(header) + " |")
    out.append("|" + "|".join("---" for _ in header) + "|")
    for r in rows:
        out.append("| " + " | ".join(fmt(r[h]) for h in header) + " |")
    out.append("")
    winner = rows[0]
    out.append(f"**Winner: `{winner['ranker']}`** "
               f"(rule: MRR, then recall@10, then p50 latency).")
    if winner["ranker"] != "fzf":
        base = next((r for r in rows if r["ranker"] == "fzf"), None)
        if base:
            out.append(f"Vs fzf baseline: MRR {fmt(base['mrr'])} -> "
                       f"{fmt(winner['mrr'])}, recall@10 "
                       f"{fmt(base['recall@10'])} -> {fmt(winner['recall@10'])}.")
    out.append("")
    out.append("Per-case ranks (None = not returned):")
    out.append("")
    for i, c in enumerate(cases):
        per = ", ".join(f"{r['ranker']}={r['per_case_rank'][i]}" for r in rows)
        out.append(f"- `{c['query']}` -> `{c['expected']}`: {per}")
    return "\n".join(out) + "\n"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--cases", required=True)
    ap.add_argument("--rankers", default=",".join(REGISTRY),
                    help=f"comma list among: {','.join(REGISTRY)}")
    ap.add_argument("--k", type=int, default=100)
    ap.add_argument("--report", help="also write the markdown report here")
    args = ap.parse_args()

    names = [n for n in args.rankers.split(",") if n]
    unknown = [n for n in names if n not in REGISTRY]
    if unknown:
        die(f"unknown ranker(s): {', '.join(unknown)} "
            f"(available: {', '.join(REGISTRY)})")

    cases = load_cases(args.cases)
    libraries = {}
    for c in cases:
        if c["library"] not in libraries:
            text = Path(c["library"]).read_text().splitlines()
            libraries[c["library"]] = [l for l in text if l.strip()]

    rows = [evaluate(n, REGISTRY[n], cases, libraries, args.k) for n in names]
    rows.sort(key=lambda r: (-r["mrr"], -r["recall@10"], r["p50_ms"]))

    report = make_report(rows, cases, args)
    print(report)
    if args.report:
        Path(args.report).parent.mkdir(parents=True, exist_ok=True)
        Path(args.report).write_text(report)
    return 0


if __name__ == "__main__":
    sys.exit(main())
