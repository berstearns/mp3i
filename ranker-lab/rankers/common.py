"""Shared text normalization for all rankers.

Filenames encode words with -_./ separators; queries use spaces. Mapping
both onto one token space is the single biggest lever against the observed
failure class ("be that guy" vs be-that-guy.mp3).
"""

import re

_SEP = re.compile(r"[-_./\\\s]+")


def normalize(s: str) -> str:
    s = s.lower()
    s = re.sub(r"\.(mp3|mp4|m4a|flac|ogg|opus|wav)$", "", s)
    return " ".join(t for t in _SEP.split(s) if t)
