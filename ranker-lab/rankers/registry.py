"""The official list of candidate rankers — one strategy per module.

Contract — every ranker is a pure function:

    rank(query: str, library: list[str]) -> list[str]

It returns library paths ordered best-first (a subset is fine: only paths
considered matches). No side effects, no I/O besides the fzf subprocess in
the baseline. This deliberately mirrors the music-search-svc provider
contract, so promoting a winner into the service is mechanical.

Add a strategy:
    1. new module in rankers/ with one rank_*() function
    2. import it here and add ONE REGISTRY line
The bench runner, metrics, report and winner rule pick it up automatically.
"""

from .fzf_baseline import rank_fzf
from .toknorm import rank_toknorm
from .tfidf3 import rank_tfidf3

REGISTRY = {
    "fzf": rank_fzf,          # the baseline — every report is "vs fzf"
    "toknorm": rank_toknorm,
    "tfidf3": rank_tfidf3,
}
