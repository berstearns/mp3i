"""Candidate ranking functions ("rankers") for the music-search benchmark.

Contract — every ranker is a pure function:

    rank(query: str, library: list[str]) -> list[str]

It returns library paths ordered best-first (a subset is fine: only paths
considered matches). No side effects, no I/O besides the fzf subprocess in
the baseline. Add a ranker = write the function + one REGISTRY line; the
bench runner, metrics and report pick it up automatically.

The eventual winner gets wired into music-search-svc as a provider — this
module deliberately mirrors the provider contract (query + library in,
ordered paths out) so promotion is mechanical.
"""

import math
import re
import subprocess
from collections import Counter

# --- shared normalization ----------------------------------------------------
# Filenames encode words with -_./ separators; queries use spaces. Mapping
# both onto one token space is the single biggest lever against the observed
# failure class ("be that guy" vs be-that-guy.mp3).

_SEP = re.compile(r"[-_./\\\s]+")


def normalize(s: str) -> str:
    s = s.lower()
    s = re.sub(r"\.(mp3|mp4|m4a|flac|ogg|opus|wav)$", "", s)
    return " ".join(t for t in _SEP.split(s) if t)


# --- baseline: fzf --filter --------------------------------------------------

def rank_fzf(query, library):
    proc = subprocess.run(
        ["fzf", "--filter", query],
        input="\n".join(library) + "\n",
        capture_output=True, text=True,
    )
    return [l for l in proc.stdout.splitlines() if l]


# --- challenger: normalized token matching -----------------------------------
# All query tokens must appear as substrings of the normalized path. Exact
# phrase match outranks scattered tokens; shorter paths outrank longer ones
# (less unrelated material). Cheap, transparent, no training.

def rank_toknorm(query, library):
    q = normalize(query)
    tokens = q.split()
    if not tokens:
        return []
    scored = []
    for path in library:
        p = normalize(path)
        positions = [p.find(t) for t in tokens]
        if any(pos < 0 for pos in positions):
            continue
        phrase_bonus = 0 if q in p else 1
        scored.append(((phrase_bonus, sum(positions), len(p)), path))
    scored.sort(key=lambda x: x[0])
    return [path for _, path in scored]


# --- challenger: char-3gram TF-IDF cosine ------------------------------------
# A small learned-statistics model (IDF fitted on the library at query time):
# robust to typos and partial words, no external dependency. The shape of a
# "potentially ML-based" ranker — swap this body for an embedding model later
# without touching the contract.

def _grams(s, n=3):
    s = f" {s} "
    return Counter(s[i:i + n] for i in range(len(s) - n + 1))


def rank_tfidf3(query, library):
    docs = {path: _grams(normalize(path)) for path in library}
    df = Counter()
    for g in docs.values():
        df.update(g.keys())
    n_docs = len(docs)
    idf = {t: math.log(n_docs / (1 + c)) + 1 for t, c in df.items()}

    qg = _grams(normalize(query))
    qvec = {t: c * idf.get(t, math.log(n_docs) + 1) for t, c in qg.items()}
    qnorm = math.sqrt(sum(v * v for v in qvec.values())) or 1.0

    scored = []
    for path, g in docs.items():
        dvec = {t: c * idf[t] for t, c in g.items()}
        dot = sum(qvec[t] * dvec[t] for t in qvec.keys() & dvec.keys())
        if dot <= 0:
            continue
        dnorm = math.sqrt(sum(v * v for v in dvec.values())) or 1.0
        scored.append((dot / (qnorm * dnorm), path))
    scored.sort(key=lambda x: (-x[0], x[1]))
    return [path for _, path in scored]


REGISTRY = {
    "fzf": rank_fzf,          # the baseline — every report is "vs fzf"
    "toknorm": rank_toknorm,
    "tfidf3": rank_tfidf3,
}
