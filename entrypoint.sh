#!/usr/bin/env bash
# Seed config into the shared music folder, bring MPD up, hand over the terminal.
#
# Invariant: the music folder is the only place this writes. Nothing persists
# anywhere else in the container.
set -euo pipefail

CFG="${XDG_CONFIG_HOME:-/music/.mp3i}"
SKEL=/etc/mp3i/skel

if [ ! -d /music ]; then
    echo "mp3i: ERROR — /music is not mounted." >&2
    exit 1
fi
if [ ! -w /music ]; then
    echo "mp3i: ERROR — /music is not writable by uid $(id -u)." >&2
    echo "mp3i: the shared folder must be owned by your host user." >&2
    exit 1
fi

# First-run seeding only — never clobber edits sitting beside the music.
mkdir -p "${CFG}"
for part in mpd ncmpcpp beets; do
    if [ ! -e "${CFG}/${part}" ] && [ -e "${SKEL}/${part}" ]; then
        cp -r "${SKEL}/${part}" "${CFG}/${part}"
    fi
done
mkdir -p "${CFG}/mpd/playlists" "${CFG}/beets" /music/playlists

# MPD's scanner already skips dot-entries, but .mpdignore makes it explicit and
# survives any future change to that default.
if [ ! -f /music/.mpdignore ]; then
    printf '.mp3i\n' >/music/.mpdignore
fi

# rmpc's config schema shifts between releases, so generate it from the binary
# that is actually installed rather than shipping a hand-written file that might
# fail to parse. Falling back to rmpc's built-in defaults is fine.
if [ ! -f "${CFG}/rmpc/config.ron" ]; then
    mkdir -p "${CFG}/rmpc"
    rmpc config >"${CFG}/rmpc/config.ron" 2>/dev/null \
        || rm -f "${CFG}/rmpc/config.ron"
fi

# Runs every start, not just the first: the config above is generated once and
# then owned by the user, so an existing install would otherwise never learn the
# action keybinds. It is a no-op once its marker is in the file.
mp3i-act-install || true

# The verbs the keybinds save into. Creating it up front means the first `ml`
# writes into a playlist that `mp3i pl ls` and `mp3i play later` already know.
mkdir -p "${CFG}/actions"
if [ ! -f /music/playlists/later.txt ]; then
    printf '# later — saved from the rmpc TUI with `ml` (see mp3i-act)\n' \
        >/music/playlists/later.txt
fi

# Warn rather than silently play to a null sink.
if [ ! -S "${XDG_RUNTIME_DIR}/pipewire-0" ]; then
    echo "mp3i: WARNING — ${XDG_RUNTIME_DIR}/pipewire-0 not mounted; there will be no audio." >&2
fi

if ! pgrep -u "$(id -u)" -x mpd >/dev/null 2>&1; then
    # Startup chatter (wildmidi, avahi, first-run "no database") goes to the log,
    # not onto your terminal in the middle of CLI output.
    mpd "${CFG}/mpd/mpd.conf" 2>>"${CFG}/mpd/mpd.log"
    # MPD only flushes its database on clean shutdown. Without this the
    # container's `--rm` kills it outright and all tracks are rescanned every
    # launch. NOTE: this trap only works because nothing below uses `exec` —
    # exec would replace the shell and discard it.
    # Kill, then WAIT for the process to actually go: the database is written
    # during shutdown, so exiting the container before mpd finishes would lose
    # exactly the work this is meant to preserve.
    shutdown_mpd() {
        mpd --kill "${CFG}/mpd/mpd.conf" >/dev/null 2>&1 || return 0
        for _ in $(seq 1 100); do
            pgrep -u "$(id -u)" -x mpd >/dev/null 2>&1 || return 0
            sleep 0.1
        done
    }
    trap shutdown_mpd EXIT INT TERM
    for _ in $(seq 1 50); do
        mpc -h 127.0.0.1 -p 6600 status >/dev/null 2>&1 && break
        sleep 0.2
    done
    if ! mpc -h 127.0.0.1 -p 6600 status >/dev/null 2>&1; then
        echo "mp3i: ERROR — mpd did not come up on 127.0.0.1:6600." >&2
        echo "mp3i: see ${CFG}/mpd/mpd.log" >&2
        exit 1
    fi
fi

case "${1:-}" in
    shell) set -- bash ;;            # prompt with mpd already running
    pl)    shift; set -- mp3i-pl "$@" ;;
    act)   shift; set -- mp3i-act "$@" ;;   # same verbs the TUI keys fire
    # `mp3i scan` blocks until the full library scan finishes, so the database
    # is complete when the trap flushes it. Ordinary short commands would
    # otherwise exit mid-scan and leave nothing to persist.
    scan)  set -- mpc -h 127.0.0.1 -p 6600 update --wait ;;
    # `mp3i up` runs this: hold the container open so MPD outlives any single
    # command. docker stop -> SIGTERM -> the trap above flushes the database.
    daemon) set -- sleep infinity ;;
esac

# Deliberately NOT `exec` — the EXIT trap above has to survive so MPD shuts down
# cleanly and writes its database.
"$@"
exit $?
