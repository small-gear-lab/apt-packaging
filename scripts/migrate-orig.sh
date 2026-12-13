#!/bin/bash
# Gather the `orig` directories (the sources the debs are built from: upstream tarballs, vendor tarballs) in the data directory of the user, one for each release:
#   $XDG_DATA_HOME/sgl-packaging/<codename>/<package>/orig        (default: ~/.local/share/...)
# from where they were before:
#   1. $XDG_CACHE_HOME/<name>-dl/orig                              the first layout (the host, which is the release of /etc/os-release)
#   2. $XDG_DATA_HOME/sgl-packaging/<package>/orig                 the layout without a release (the host)
#   3. the home of a container, ~/.cache/sgl-build/<codename>/home/.cache/<name>-dl/orig and .../home/.local/share/sgl-packaging/<package>/orig
# scripts/build-in-release.sh mounts the directory of the release into the container, so the sources are on the host and not in a cache.
# Safe to run again: nothing is overwritten (an entry that is in both places stays where it is, and is listed). With --dry-run it only says what it would do.
#
#   scripts/migrate-orig.sh [--dry-run]
set -euo pipefail
dry=0
[ "${1:-}" = --dry-run ] && dry=1
cache=${XDG_CACHE_HOME:-$HOME/.cache}
data=${XDG_DATA_HOME:-$HOME/.local/share}/sgl-packaging
host=$(. /etc/os-release && echo "$VERSION_CODENAME")

# <package dir>  <name of its <name>-dl directory>
pairs=(
    "aria2 aria2-dl"
    "cosmic cosmic-dl"
    "curl curl-dl"
    "fonts-shippori-mincho fonts-shippori-mincho-dl"
    "ngtcp2-crypto-rustls ngtcp2-crypto-rustls-dl"
    "obs-backgroundremoval obs-backgroundremoval-dl"
    "openssl4 openssl4-dl"
    "rustls-ffi-quic rustls-ffi-quic-dl"
    "rustls-ffi rustls-ffi-dl"
    "software-properties software-properties-dl"
    "storytold-effectcraft effectcraft-dl"
    "storytold-filmcraft filmcraft-dl"
    "storytold-photocraft photocraft-dl"
    "storytold-vectorcraft vectorcraft-dl"
    "neovide neovide-dl"
)

# move every entry of <old> to <new>, but not over one that is there
move() {
    local old=$1 new=$2 e
    [ -d "$old" ] || return 0
    echo "$old  ->  $new"
    [ "$dry" = 1 ] && return 0
    mkdir -p "$new"
    for e in "$old"/* "$old"/.[!.]*; do
        [ -e "$e" ] || [ -L "$e" ] || continue
        if [ -e "$new/$(basename "$e")" ]; then echo "  stays (already in the new place): $(basename "$e")"; else mv "$e" "$new/"; fi
    done
    rmdir "$old" 2>/dev/null || true
}

for pair in "${pairs[@]}"; do
    read -r pkg dl <<<"$pair"
    move "$cache/$dl/orig" "$data/$host/$pkg/orig"        # 1. the host, first layout
    move "$data/$pkg/orig" "$data/$host/$pkg/orig"        # 2. the host, layout without a release
    for home in "$cache"/sgl-build/*/home; do
        [ -d "$home" ] || continue
        cn=$(basename "$(dirname "$home")")
        move "$home/.cache/$dl/orig" "$data/$cn/$pkg/orig"                  # 3. a container: first layout
        move "$home/.local/share/sgl-packaging/$pkg/orig" "$data/$cn/$pkg/orig"   # 3. a container: layout without a release
    done
    rmdir "$data/$pkg" 2>/dev/null || true
done
