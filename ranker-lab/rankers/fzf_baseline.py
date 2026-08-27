"""Strategy: `fzf` — THE BASELINE.

Exactly what `mp3i pick` does today: fzf's fuzzy matcher in --filter mode
(same scoring as the interactive picker). Every benchmark report reads as
"X vs this".
"""

import subprocess


def rank_fzf(query, library):
    proc = subprocess.run(
        ["fzf", "--filter", query],
        input="\n".join(library) + "\n",
        capture_output=True, text=True,
    )
    return [l for l in proc.stdout.splitlines() if l]
