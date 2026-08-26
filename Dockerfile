# mp3i — self-contained MPD music stack.
#
# Why a container: the host's pacman DB is behind its mirrors, so `pacman -S mpd`
# 404s. A fresh image syncs its own DB against current mirrors, so this installs
# cleanly and leaves the host untouched — no -Syu, no reboot, no AUR rebuilds.
#
# Host contact surface is exactly ONE folder: the music directory. Every file the
# stack needs to persist (MPD database, beets library, all configs) is written
# under <music>/.mp3i/ — hidden, so MPD's scanner walks past it. Move the folder
# and the entire setup moves with it.
#
# The one non-folder item crossing the boundary is the PipeWire socket, without
# which there is no audio path at all.

FROM archlinux:latest

# Match the host user so the mounted music folder and PipeWire socket are usable.
ARG UID=1000
ARG GID=1000
ARG USERNAME=mp3i

RUN pacman -Syu --noconfirm --needed \
        mpd mpc rmpc ncmpcpp beets \
        libpipewire pipewire \
        ffmpeg chromaprint \
        python-requests python-pyacoustid \
        ncurses which less \
    && pacman -Scc --noconfirm \
    && rm -rf /var/cache/pacman/pkg/* /var/lib/pacman/sync/*

RUN groupadd -g "${GID}" "${USERNAME}" 2>/dev/null || true \
    && useradd -m -u "${UID}" -g "${GID}" -G audio -s /bin/bash "${USERNAME}" \
    && mkdir -p /music \
    && chown "${UID}:${GID}" /music

# Defaults ship in skel/ and are copied into <music>/.mp3i/ on first run only, so
# rebuilding the image never clobbers edits that live beside your music.
COPY skel/ /etc/mp3i/skel/
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
COPY bin/ /usr/local/bin/
RUN chmod +x /usr/local/bin/entrypoint.sh /usr/local/bin/mp3i-pl \
                /usr/local/bin/mp3i-act /usr/local/bin/mp3i-act-install \
    && chmod -R a+rX /etc/mp3i/skel

USER ${USERNAME}
WORKDIR /music

# Every one of mpd, ncmpcpp, beets and rmpc honours XDG_CONFIG_HOME, so a single
# variable relocates the whole stack's state into the shared folder.
ENV XDG_CONFIG_HOME=/music/.mp3i \
    XDG_RUNTIME_DIR=/run/user/1000 \
    HOME=/home/mp3i \
    TERM=xterm-256color

VOLUME ["/music"]
EXPOSE 6600

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["rmpc"]
