music := env_var_or_default("MP3I_MUSIC", env_var("HOME") / "Music")

default: play

# --- daemon lifecycle (playback needs this) --------------------------------

# Start the long-lived container. Playback outlives individual commands.
up:
    ./mp3i up

# Stop it — MPD shuts down cleanly and flushes its database
down:
    ./mp3i down

status:
    ./mp3i status

# Prove sound is actually leaving the container (host-side sink-input check).
# `mpc outputs` is NOT proof — see the note in mp3i and skel/mpd/mpd.conf.
audio-check:
    ./mp3i audio-check

# Full library scan; blocks until complete so the database persists
scan:
    ./mp3i --no-audio scan

# Build the image, matching host uid/gid so the shared folder stays writable
build:
    docker build \
        --build-arg UID=$(id -u) \
        --build-arg GID=$(id -g) \
        -t mp3i:latest .

# Rebuild ignoring cache — use after an upstream Arch package change
rebuild:
    docker build --no-cache \
        --build-arg UID=$(id -u) \
        --build-arg GID=$(id -g) \
        -t mp3i:latest .

play:
    ./mp3i

ncmpcpp:
    ./mp3i ncmpcpp

shell:
    ./mp3i shell

# --- playlists -------------------------------------------------------------

# List playlists with resolved track counts
pls:
    ./mp3i --no-audio pl ls

# Play a playlist:  just pl auto-hype
pl NAME *FLAGS:
    ./mp3i pl play {{ NAME }} {{ FLAGS }}

# Show which lines of a playlist fail to resolve
doctor NAME:
    ./mp3i --no-audio pl doctor {{ NAME }}

# Search the track index:  just find glass animals
find +QUERY:
    ./mp3i --no-audio pl search {{ QUERY }}

# Rebuild the sqlite track index
index:
    ./mp3i --no-audio pl index

pstats:
    ./mp3i --no-audio pl stats

# --- library ---------------------------------------------------------------

# Catalog a folder in beets (in place — never moves or rewrites files)
catalog SRC:
    ./mp3i --no-audio beet import -A {{ SRC }}

stats:
    ./mp3i --no-audio beet stats

# Publish MPD on 127.0.0.1:6600 for host-side mpc / xmobar
serve:
    ./mp3i --expose-mpd shell

# Verify the container really reaches the host PipeWire daemon
check:
    @echo "== image:"   && docker images mp3i:latest --format '{{{{.Repository}}}}:{{{{.Tag}}}} {{{{.Size}}}}'
    @echo "== socket:"  && ls -l "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/pipewire-0"
    @echo "== music:"   && ls -d "{{ music }}"
    @echo "== outputs:" && ./mp3i mpc outputs

# Show where state lives
state:
    @find "{{ music }}/.mp3i" -maxdepth 2 2>/dev/null || echo "no state yet — run: just play"
