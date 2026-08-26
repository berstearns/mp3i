# mp3i Commands Reference

Complete guide to mp3i commands, keybindings, and playback control.

---

## Quick Start

```bash
mp3i up                      # Start the daemon (required first)
mp3i pl ls                   # List your playlists
mp3i play <playlist-name>    # Start playing
mp3i next / toggle / status  # Control playback
mp3i down                    # Stop (when done)
```

---

## TUI (Text User Interface)

### rmpc (Default)

Launch with:
```bash
mp3i                # or: mp3i rmpc
```

**Keybindings:**

| Key | Action |
|-----|--------|
| `>` | **Next track** |
| `<` | **Previous track** |
| `p` | Play / Pause |
| `j` / `k` | Navigate down / up (queue) |
| `↓` / `↑` | Navigate down / up (queue) |
| `Space` | Mark item (multi-select) |
| `/` | Search |
| `c` | Toggle consume |
| `d` | Delete selected track from queue |
| `?` | Show help (full keybindings) |
| `q` | Quit |

**Actions on the item under the cursor — the `m` prefix:**

| Key | Action |
|-----|--------|
| `mp` | **Play now**, keeping the rest of the queue |
| `mt` | **Top of queue** — insert after the current song, plays next |
| `ml` | **Save for later** → appends to `playlists/later.txt` |
| `ma` | Append to the end of the queue |
| `mR` | Replace the whole queue with it |
| `mb` | **Back** — undo the last of the above; press twice to redo |

These act on the marked/hovered item(s), falling back to the currently playing
track when the pane exposes none. Results appear in the status bar.

**`mb` restores the whole queue**, plus the song and the second you were at.
That is the answer to "I played one song and lost everything": with `consume`
on — check line 3 of `mp3i status` — MPD removes a track from the queue as soon
as you play away from it, so `<` cannot walk back. `mb` can, because the queue
was snapshotted before the action. It is one step deep, and `ml` never
overwrites that step. `c` toggles consume off inside rmpc.

All five run one dispatcher — `mp3i-act <verb>` — so new tooling is a new verb,
not a config rewrite. Add your own by dropping an executable into
`<music>/.mp3i/actions/<name>` and binding
`ExternalCommand(command: ["mp3i-act", "<name>"], description: "…")`. It receives
`$MP3I_FILE`, `$MP3I_FILES`, `$MP3I_LABEL`, and its stdout becomes the status
message. The same verbs work from the host:

```bash
mp3i act later 'rock/song.mp3'
mp3i play later
```

**Tips:**
- Use arrow keys to navigate playlists and queue
- Press `?` inside rmpc for the complete keybinding reference — the `m` actions
  are listed there too, with their descriptions
- Search with `/` then type to filter tracks

---

### ncmpcpp (Advanced)

Launch with:
```bash
mp3i ncmpcpp
```

Includes spectrum visualizer.

**Keybindings:**

| Key | Action |
|-----|--------|
| `>` | **Next track** |
| `<` | **Previous track** |
| `p` | Play / Pause |
| `Space` | Toggle play/pause or select in lists |
| `j` / `k` | Navigate down / up |
| `↓` / `↑` | Navigate down / up |
| `1` - `9` | Jump to playlist / menu |
| `/` | Search |
| `u` | Update library / rescan |
| `+` / `-` | Increase / decrease volume |
| `z` | Previous album |
| `x` | Next album |
| `?` | Help |
| `q` | Quit |

---

### shell

Launch an interactive bash prompt with MPD running:
```bash
mp3i shell
```

Use any `mpc` command directly:
```bash
mpc status
mpc next
mpc volume +10
```

---

## Command-Line Control

Use these from any terminal (even while TUI is running):

### Playback Control

```bash
mp3i play <target>           # Load and play (playlist, dir, or fuzzy search)
mp3i play <target> -s        # Play shuffled
mp3i play <target> -a        # Append to queue (don't replace)
mp3i play                    # Resume current playback

mp3i next                    # Skip to next track
mp3i prev                    # Go to previous track
mp3i toggle                  # Play / Pause
mp3i pause                   # Pause playback
mp3i resume                  # Resume playback (same as bare `play`)
mp3i stop                    # Stop playback

mp3i status                  # Show what's playing
mp3i current                 # Show current track only
mp3i queue                   # Show the queue (playlist)
```

### Queue Management

```bash
mp3i clear                   # Empty the queue
mp3i crop                    # Keep only current track
mp3i shuffle                 # Randomly reorder queue
```

### Playback Modes

```bash
mp3i random on/off           # Toggle random (shuffle) mode
mp3i repeat on/off           # Toggle repeat mode
mp3i single on/off           # Toggle single-track mode
mp3i consume on/off          # Toggle consume mode (delete as played)
```

### Volume

```bash
mp3i volume 50               # Set volume to 50%
mp3i volume +10              # Increase by 10
mp3i volume -5               # Decrease by 5
mp3i vol <value>             # Shorthand for volume
```

### Seeking

```bash
mp3i seek 50%                # Seek to 50% of track
mp3i seek +30                # Skip forward 30 seconds
mp3i seek -15                # Rewind 15 seconds
mp3i seek 1:30               # Seek to 1m 30s
```

---

## Playlist Management

### List & Browse

```bash
mp3i plist                   # List playlists, directories & subfolders (auto-columns)
mp3i plist -c 2              # Force 2 columns
mp3i plist -c 3              # Force 3 columns
mp3i plist -d 3              # Include subfolders 3 levels deep (default 2)
mp3i pl ls                   # List all playlists with track counts
mp3i pl show <name>          # Show tracks in a playlist (no playback)
mp3i pl search <query>       # Search the track index
```

### Create & Edit

```bash
mp3i pl new <name>           # Create a new empty playlist
mp3i pl add <name> '<pattern>'  # Add entries to playlist

# Examples:
mp3i pl add focus '~brian eno'
mp3i pl add rock 'rock/'
mp3i pl add ambient 're:^ambient/'
```

### Debugging

```bash
mp3i pl doctor <name>        # Show lines that don't resolve
mp3i pl export <name>        # Write native MPD .m3u file
mp3i pl stats                # Show index & play history
mp3i pl index                # Rebuild the sqlite track index
```

---

## Library Management

### Scanning

```bash
mp3i scan                    # Full library rescan (blocks until complete)
```

### Cataloging with Beets

```bash
mp3i beet import -A /path/to/music    # Catalog without autotagging
mp3i beet ls rock                     # Query the catalog
mp3i beet ls -a artist 'Brian Eno'    # Query by artist
```

For more beets commands: `mp3i beet --help`

---

## Browsing & Discovery

### List Playlists & Directories

```bash
mp3i plist                   # Smart column layout (auto-sized)
mp3i plist -c 1              # Force 1 column (list view)
mp3i plist -c 2              # Force 2 columns
mp3i plist -c 3              # Force 3 columns
mp3i plist -d 1              # Top-level folders only (no subfolders)
mp3i plist -d 3              # Also list subfolders 3 levels deep
```

**Output:**
- 📀 = Playlist (magenta)
- 📁 = Directory (cyan)
- 📂 = Subfolder (dim cyan), shown as `parent/child` — pass it straight to `mp3i play`

**Features:**
- Auto-detects terminal width
- Playlists first, then top-level directories, then subfolders
- Subfolders go 2 levels deep by default; `-d N` changes that
- Smart column wrapping for wide terminals
- Manual column control with `-c`

### Search for Songs (Exact Match)

```bash
mp3i ms 'wind'               # Find songs with "wind" in path
mp3i ms 'wind' 'change'      # Find songs with BOTH "wind" AND "change"
mp3i ms '[wind,naruto]'      # Array syntax: AND match all patterns
mp3i ms '[wind,naruto,akeboshi]'  # Match all three patterns
mp3i ms -p 'scorpions'       # Play first match (clear queue, add, play)
mp3i ms --play '[brian,eno]' # Play first match from results
```

**Behavior:**
- **AND logic by default** — all patterns must match
- Case-insensitive matching
- Searches against file paths (relative to music root)
- Multiple patterns can be passed as args or as comma-separated array `[p1,p2,p3]`
- Useful for pinpointing exact songs without fuzzy search

**Flags:**
```bash
-p, --play                   # Play first match (clears queue, adds song, starts playback)
```

**Examples:**
```bash
mp3i ms 'scorpions'          # List all Scorpions tracks
mp3i ms -p 'scorpions'       # Play first Scorpions track
mp3i ms '[naruto,wind]'      # Find Naruto songs with "wind" in title
mp3i ms --play '[brian,eno]' # Play first Brian Eno track
mp3i ms 'french' 'lesson'    # Find French lesson tracks
```

**Workflow:**
```bash
mp3i up
mp3i ms '[wind,naruto]'      # Search and view results
mp3i ms -p '[wind,naruto]'   # Play the song directly
```

### Interactive Picker (fzf)

```bash
mp3i pick                    # Browse entire library with fzf
mp3i pick 'ambient'          # Browse with initial filter
mp3i pick -k                 # Stay open after each pick (Esc quits)
mp3i pick -k 'bonobo'        # Both
```

**Inside fzf:**

| Key | Action |
|-----|--------|
| Type | Filter results |
| `Tab` | Multi-select |
| `Enter` | Play selection (replace queue) |
| `Ctrl-A` | Append selection to queue |
| `Ctrl-S` | Save selection as new playlist |
| `Esc` | Cancel (in `-k` mode: quit the picker) |

**Keep mode (`-k`, `--keep`, `--continue`):**

By default the picker closes after one action. With `-k` it reopens
immediately, so you can queue up several tracks in one sitting — `Esc` is the
way out. Your typed filter carries over into the next round instead of
resetting, and a query that matches nothing does not end the session.

Note that `Enter` still means *replace the queue and play*, every round — use
`Ctrl-A` to keep stacking tracks onto the queue, or the second `Enter` will
wipe what the first one added.

The track list is snapshotted when the picker starts, so files added to the
library mid-session only show up after restarting `mp3i pick`.

---

## Daemon Lifecycle

### Starting & Stopping

```bash
mp3i up                      # Start the daemon (required for playback)
mp3i status                  # Check if daemon is running
mp3i down                    # Stop gracefully (flushes database)
```

**Why `up` matters:**

- **Without `mp3i up`**: Each command runs in a throwaway container. Music stops when the command exits.
- **With `mp3i up`**: Daemon runs continuously. Commands enter it via `docker exec`. Music keeps playing.

---

## Utilities

### Audio Verification

```bash
mp3i audio-check             # ONLY definitive proof sound reaches host
```

Returns:
- ✅ `AUDIO OK` — MPD is streaming to your speakers
- ❌ `NO AUDIO` — MPD is playing but no host sink. Check `mpd.log`

### Configuration

```bash
mp3i --music <dir>           # Use a different music folder (one-time)
mp3i --no-audio              # Skip PipeWire (silent, for indexing)
mp3i --expose-mpd            # Publish 127.0.0.1:6600 for host mpc
```

### Advanced

```bash
mp3i mpc <command>           # Run any raw MPD command
mp3i shell                   # Bash prompt with MPD running
```

---

## Playlist Pattern Syntax

Playlists are `.txt` files. One entry per line. Patterns:

| Pattern | Meaning | Example |
|---------|---------|---------|
| `path/file.mp3` | Literal path (relative to music root) | `rock/song.mp3` |
| `path/dir/` | Directory | `ambient/` |
| `*.mp3` | Glob pattern | `rock/*.mp3` |
| `re:regex` | Regex against relative path | `re:^phonk.*slowed` |
| `~word word` | Fuzzy (all words, case-insensitive) | `~glass animals` |
| `@other-pl` | Include another playlist | `@meditation-add-ons` |
| `!word` | Exclude lines containing word | `!pimsleur` |
| `# comment` | Comment (ignored) | `# My favorites` |

**Example playlist:**

```
# My focus session
~brian eno
re:^ambient/
rock/*.mp3
@meditation-extras
!talk-only
```

---

## Help & Documentation

```bash
mp3i help                    # Show all commands (or: mp3i --help, -h)
mp3i help <topic>            # Help on a specific topic

# Available topics:
mp3i help daemon             # Explain the daemon model
mp3i help playlists          # Playlist syntax & patterns
mp3i help audio              # Troubleshoot sound issues
```

---

## Environment Variables

```bash
MP3I_MUSIC=/path/to/music    # Override default music folder
MP3I_IMAGE=mp3i:latest       # Override Docker image
MP3I_CONTAINER=mp3i          # Override container name
```

---

## Complete Examples

### Example 1: Play Rock Shuffled

```bash
mp3i up                      # Start daemon
mp3i play rock -s            # Play rock playlist, shuffled
mp3i status                  # See current track
mp3i next                    # Skip to next
mp3i down                    # Stop
```

### Example 2: Create & Play Ambient Playlist

```bash
mp3i pl new ambient          # Create playlist
mp3i pl add ambient '~brian eno'
mp3i pl add ambient 're:^ambient/'
mp3i pl doctor ambient       # Check for errors

mp3i up
mp3i pl play ambient         # Play it
```

### Example 3: Browse Library Interactively

```bash
mp3i up
mp3i pick 'phonk'            # fzf browser filtered to 'phonk'
# Select with Tab, press Enter to play
```

### Example 4: Append to Current Queue

```bash
mp3i up
mp3i play rock               # Load rock playlist
mp3i status                  # See queue
mp3i play ambient -a         # Append ambient to queue
mp3i queue                   # See both playlists queued
```

### Example 5: Verify Audio Is Working

```bash
mp3i up
mp3i play rock
mp3i audio-check             # Proves sound reaches speakers
```

---

## Troubleshooting

### "mp3i: down — start it with: mp3i up"
You forgot to start the daemon. Run: `mp3i up`

### "Nothing matches 'X'"
Typo in playlist name. Try: `mp3i pl ls` to see options, or `mp3i play <TAB>` for tab-completion.

### No Sound
Run: `mp3i audio-check`

If it fails, check the log:
```bash
grep -i 'failed\|error' ~/.mp3i/mpd/mpd.log | tail -20
```

### Playlist Lines Don't Resolve
Use: `mp3i pl doctor <playlist-name>`

---

## Keyboard Shortcuts (Quick Reference)

### rmpc TUI
- `n` = next
- `p` = prev
- `Space` = play/pause
- `?` = help

### ncmpcpp TUI
- `>` = next
- `<` = prev
- `p` = play/pause
- `?` = help

### Command-Line Shortcuts
```bash
mp3i n              # Shorthand for mp3i next
mp3i s              # Show status
mp3i t              # Toggle play/pause
mp3i play <TAB>     # Tab-complete playlists
```

---

## See Also

- [README.md](../README.md) — Architecture & setup
- [docs/](.) — Other documentation
- `mp3i help` — In-CLI help

