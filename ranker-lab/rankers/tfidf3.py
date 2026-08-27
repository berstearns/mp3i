"""Strategy: `tfidf3` — char-3gram TF-IDF cosine similarity.

A small learned-statistics model (IDF fitted on the library at query time):
robust to typos and partial words, no external dependency. This is the
"potentially ML-based" slot — swap this body for an embedding model later
without touching the rank() contract.
"""

import math
from collections import Counter

from .common import normalize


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
