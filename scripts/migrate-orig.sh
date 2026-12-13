#!/bin/bash
# Move the `orig` directories (the sources the debs are built from) out of the cache directory into the data directory of the user:
#   $XDG_CACHE_HOME/<name>-dl/orig  ->  $XDG_DATA_HOME/sgl-packaging/<package>/orig     (default: ~/.cache and ~/.local/share)
# once for the host and once for each container home (~/.cache/sgl-build/<codename>/home, where HOME is that directory). Safe to run again:
# nothing is overwritten (an entry that is in both places stays where it is, and is listed). With --dry-run it only says what it would do.
#
#   scripts/migrate-orig.sh [--dry-run]
set -euo pipefail
dry=0
[ "${1:-}" = --dry-run ] && dry=1
cache=${XDG_CACHE_HOME:-$HOME/.cache}
homes=("$HOME")
for h in "$cache"/sgl-build/*/home; do [ -d "$h" ] && homes+=("$h"); done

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
)

for home in "${homes[@]}"; do
    if [ "$home" = "$HOME" ]; then c=$cache; d=${XDG_DATA_HOME:-$HOME/.local/share}; else c=$home/.cache; d=$home/.local/share; fi
    for pair in "${pairs[@]}"; do
        read -r pkg dl <<<"$pair"
        old=$c/$dl/orig
        new=$d/sgl-packaging/$pkg/orig
        [ -d "$old" ] || continue
        echo "$old  ->  $new"
        [ "$dry" = 1 ] && continue
        mkdir -p "$new"
        for e in "$old"/* "$old"/.[!.]*; do
            [ -e "$e" ] || [ -L "$e" ] || continue
            if [ -e "$new/$(basename "$e")" ]; then echo "  stays (already in the new place): $(basename "$e")"; else mv "$e" "$new/"; fi
        done
        rmdir "$old" 2>/dev/null || true
    done
done
