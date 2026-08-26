# mp3i

Containerised MPD music stack. The only host folder it touches is your music
directory — configs, MPD's database, the beets catalog and the playlist index all
live inside it.

Main folder: **`~/Music`** by default (override with `MP3I_MUSIC` or `--music`).

## Usage

**Start the daemon first — playback depends on it.**

```sh
mp3i up                         # long-lived container; MPD keeps running
mp3i play hindi -s              # a directory, random order
mp3i play rock                  # a playlist
mp3i play 'glass animals'       # fuzzy across every track
mp3i mpc toggle                 # pause / resume
mp3i mpc next                   # next / prev
mp3i status                     # what's playing
mp3i down                       # stop; MPD flushes its database on the way out
```

`play` resolves its argument in order: **playlist name** → **directory** →
**fuzzy substring**, so one verb covers all three. `-s` sets random mode (a
toggle, not a destructive reorder), `-a` appends instead of replacing the queue.
It also forces `consume off`, which otherwise deletes tracks as they play —
draining the queue and breaking `prev`.

Tab completion is installed at `~/.zsh/completions/_mp3i` and completes
playlists, directories, mpc subcommands and flags.

```sh
./mp3i                          # rmpc — default TUI client
./mp3i ncmpcpp                  # ncmpcpp + spectrum visualizer
./mp3i shell                    # bash prompt, mpd already running
./mp3i scan                     # full library scan, blocks until complete
```

Put it on `$PATH` once: `ln -s "$PWD/mp3i" ~/.local/bin/mp3i`

### Actions on the item under the cursor (rmpc)

Inside the TUI, `m` is the action prefix. It acts on whatever the cursor is on —
in the queue, in Directories, in a playlist — and falls back to the currently
playing track in panes with no item:

| key  | does                                            |
|------|-------------------------------------------------|
| `mp` | play it **now**, the rest of the queue survives |
| `mt` | put it on **top** of the queue (plays next)     |
| `ml` | save it for **later** → `playlists/later.txt`   |
| `ma` | append to the end of the queue                  |
| `mR` | replace the whole queue with it                 |
| `mb` | **back** — undo the last of those; twice = redo |

Each key result lands in rmpc's status bar. Multi-selection (`<Space>`) is
honoured, and `later` skips tracks already in the playlist rather than growing
the file.

`mb` is what makes the rest safe. Every verb that touches the queue snapshots it
first — the full track list, the song, the second you were at — so one key puts
you back exactly where you were, `mR` included. It matters more than it looks:
with **`consume` on** MPD *deletes* a track from the queue the moment you play
away from it, so "just play this one song" silently costs you your place and
`<` has nothing to go back to. `mb` snapshots too, so pressing it twice returns
you to where you pressed it.

Only one step deep, and only the last queue-changing action — `ml` deliberately
does not overwrite the undo point, since losing your way back because you
bookmarked a track would be the wrong trade. Toggle consume off with `c` if you
want the queue to stop eating itself in the first place; `mp3i play` already
forces it off for the same reason.

The keys all run one dispatcher, `mp3i-act <verb>` — the point being that adding
tooling later is one verb, not a config rewrite. Same verbs from the host:

```sh
mp3i act later 'rock/song.mp3'
mp3i play later                 # everything you saved
```

**Adding your own action:** drop an executable in `<music>/.mp3i/actions/<name>`
and bind a key to `ExternalCommand(command: ["mp3i-act", "<name>"], …)`. It gets
`$MP3I_FILE`, `$MP3I_FILES` (newline separated), `$MP3I_LABEL`, and its stdout
becomes the status-bar message. No rebuild.

The keybinds are patched into `<music>/.mp3i/rmpc/config.ron` on container start
and are marked with a `--- mp3i actions ---` comment. Edit the keys inside that
block and they stay; delete the block entirely and the next start restores it.
The pre-patch config is kept as `config.ron.mp3i-bak`.

### Why `up` matters

Without it, every command runs `docker run --rm` — the container exits when the
command finishes and takes MPD with it, so `pl play` would start the music and
immediately stop it. After `up`, commands enter the running container via
`docker exec`, and playback continues after they return.

Throwaway mode is still fine for anything non-listening: `pl ls`, `pl doctor`,
`scan`, `beet`. Those work whether or not the daemon is up.

## Playlists

Plaintext files are the source of truth; sqlite is a derived index you can
delete and rebuild. No audio file is ever touched.

```sh
./mp3i pl ls                    # playlists + resolved track counts
./mp3i pl new focus             # create <music>/playlists/focus.txt
./mp3i pl add focus '~glass animals'
./mp3i pl play focus            # load into MPD and play
./mp3i pl play focus -s         # shuffled
./mp3i pl play focus -a         # append instead of replacing the queue
./mp3i pl doctor focus          # show lines that resolve to nothing
./mp3i pl search phonk slowed   # search the index
./mp3i pl export focus          # write a native MPD .m3u
./mp3i pl stats                 # index + play history
```

### Line grammar

A playlist is a `.txt` under `<music>/playlists/`. One entry per line:

| Form | Meaning |
|---|---|
| `rock/song.mp3` | path relative to the music root |
| `/old/abs/path.mp3` | absolute path → matched by **basename** under the root |
| `rock/*.mp3` | glob, relative to the root |
| `re:^phonk.*slowed` | regex against the relative path |
| `~glass animals heat` | fuzzy — every token must appear, case-insensitive |
| `@other-playlist` | include another playlist by name |
| `!pimsleur` | drop already-matched entries containing this |
| `# ...` | comment |

A bare line with no `/` is treated as fuzzy; with a `/` it's a literal path.
Order is preserved and duplicates are dropped. Circular `@` includes are caught.

Unresolved lines are **reported, never silently skipped** — `pl doctor` lists
each one with the reason.

### Why both txt and sqlite

The `.txt` files are what you edit, diff, and back up. The sqlite db
(`<music>/.mp3i/playlists.db`) holds the track index, the resolved entries, and
play history — it makes `pl search` fast across ~1700 files and gives you
somewhere to query from. Delete it and the next command rebuilds it.

```sh
sqlite3 "$MP3I_MUSIC/.mp3i/playlists.db" \
  'SELECT playlist, COUNT(*) FROM entries GROUP BY 1 ORDER BY 2 DESC;'
```

`pl play` writes a real MPD `.m3u` into MPD's own playlist directory and calls
`mpc load`, so playlists are also visible to rmpc, ncmpcpp and any other client.

## Library cataloging (beets)

**This library is ~1700 untagged rips organized by filename and topical folder.**
beets is configured to respect that: it catalogs *in place* and never moves,
copies, or rewrites files.

```sh
./mp3i --no-audio beet import -A /music/rock      # catalog, no autotagging
./mp3i --no-audio beet ls rock
```

Disabled by default in `skel/beets/config.yaml`, each of which would modify your
audio files: `fetchart`, `embedart`, `replaygain`, `scrub`, `lyrics`. Enable one
at a time, on a copy, and verify before running library-wide. `import.copy`,
`import.move` and `import.write` are all `no` — turning `copy` on would duplicate
31 GB, and the `paths:` template would flatten your topical folders into
`Unknown Artist/Unknown Album/` because the files have no tags.

## Flags

| Flag | Effect |
|---|---|
| `--music <dir>` | share a different folder this run |
| `--no-audio` | skip the PipeWire socket — silent, for indexing/cataloging |
| `--expose-mpd` | publish `127.0.0.1:6600` for host `mpc` / xmobar |

Environment: `MP3I_MUSIC`, `MP3I_IMAGE`.

## Build

```sh
just build          # or: docker build --build-arg UID=$(id -u) -t mp3i:latest .
```

## Why a container

The host's pacman database is behind its mirrors — `pacman -S mpd` 404s because
the mirrors rotated out the exact tarball versions the local DB still lists
(`mpd-0.24.12-2`, `beets-2.12.0-1`). The supported fix is a full `pacman -Syu`,
which on this machine means a kernel bump, a reboot, and possible rebuilds across
198 AUR packages.

The container sidesteps it: the image syncs its own DB against current mirrors at
build time and got `mpd 0.24.13` / `beets 2.13.1`. The host is never modified.

## What crosses the boundary

Exactly two things:

1. **The music folder** → `/music`. The only shared directory.
2. **The PipeWire socket** → `/run/user/1000/pipewire-0`. Not a folder; without
   it there is no audio path at all. `--no-audio` drops it.

No sound daemon runs inside the container — MPD's PipeWire output plugin talks to
the host daemon over that socket.

## Where state lives

```
<your-music-folder>/
├── .mpdignore                keeps MPD from indexing .mp3i
├── playlists/*.txt           your playlists — source of truth
└── .mp3i/
    ├── playlists.db          sqlite: track index, entries, play history
    ├── mpd/
    │   ├── mpd.conf          edit, then restart the container
    │   ├── database          MPD's index
    │   ├── state             queue + playback position
    │   ├── sticker.sql       ratings / play counts
    │   └── playlists/        generated .m3u, native to MPD
    ├── ncmpcpp/config
    ├── beets/{config.yaml,library.db}
    └── rmpc/config.ron       generated from the installed binary on first run
```

`XDG_CONFIG_HOME=/music/.mp3i` relocates all four tools at once — mpd, ncmpcpp,
beets and rmpc each honour it. Paths inside `mpd.conf` are absolute on purpose:
`~` would resolve to the container's throwaway home and the database would be
lost on every `--rm`.

The setup is portable: copy the folder to another machine, run the image, and the
database, playlists and config come with it. Delete `.mp3i/` to reset.

Config edits survive image rebuilds — `entrypoint.sh` seeds from `/etc/mp3i/skel`
only when a file is absent.

## The protocol is the point

MPD is not a player with a plugin API; it is a daemon speaking a line-based TCP
protocol. Any client is just a protocol speaker:

```sh
./mp3i --expose-mpd shell
# then from the host:
printf 'status\ncurrentsong\nclose\n' | nc 127.0.0.1 6600
```

State lives in the daemon, so clients are disposable. Run rmpc in one pane, bind
`mpc` to a key, and read the same state from a status bar — all at once, all
consistent. `xmobar` already ships an MPD monitor and `haskell-libmpd` is
installed as its dependency.

## Known benign startup noise

- `wildmidi ... /etc/timidity/timidity.cfg` — MIDI decoder, only affects `.mid`.
- `Failed to create Avahi client` — zeroconf discovery, unused here.

## Search-ranking regression harness

Search behavior is backtested against a personal dataset of past failures:

```sh
scripts/AUTO-search-backtest.sh --refresh   # snapshot your library (gitignored)
scripts/AUTO-search-backtest.sh             # replay every recorded scenario
scripts/AUTO-search-backtest.sh add 'query' 'expected/track.mp3' 'note'
```

`tests/search-regressions.tsv` records each disappointing search;
`scripts/AUTO-search-func.sh` is the single ranking function under
iteration. See `docs/PLAN-search-signal-service.md` for the full design.

## Search-signal capture (optional)

A decoupled service collects a personal training dataset from your real
searches — mp3i only calls it, never owns it:

```sh
ln -s "$PWD/services/music-search-svc/music-search-svc" ~/.local/bin/
mp3i sig miss 'some query' no        # weak: didn't find it (top-10? no)
mp3i sig want 'some query' 'a/b.mp3' # strong: THIS is what I wanted
mp3i sig hit  'some query' 'a/b.mp3' # success: search worked
mp3i sig stats                       # recall@10, MRR, counts
scripts/AUTO-sync-regressions.sh     # ground truth -> backtest scenarios
```

Inside `mp3i pick`: `Ctrl-X` = miss, `Ctrl-W` = want, `Ctrl-Y` = success.
Data stays in `~/.local/share/music-search-svc/` — never in this repo.
Without the service on `$PATH`, all of this disappears and `pick` is
unchanged.

## Contributing & privacy

See `CONTRIBUTING.md`. Personal data stays out of the repo by construction:
your library snapshot (`tests/library-snapshot.txt`) and machine-local
settings (`.envrc`) are gitignored.

## License

GPL-3.0-or-later — see `COPYING`.
