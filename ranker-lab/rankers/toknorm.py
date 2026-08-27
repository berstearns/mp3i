"""Strategy: `toknorm` — separator-normalized token matching.

All query tokens must appear as substrings of the normalized path. Exact
phrase match outranks scattered tokens; shorter paths outrank longer ones
(less unrelated material). Cheap, transparent, no training.
"""

from .common import normalize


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
