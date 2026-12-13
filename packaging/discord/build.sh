#!/bin/bash
# Take the .deb of Discord as it is, from discord.com. Suite: stable.
#
# Usage: build.sh [--no-clean] [version]
#        build.sh                 ->  the newest one (discord.com/api/download redirects to its versioned file)
#        build.sh 1.0.174         ->  that version, if the vendor still serves it
#
# Checks that the deb is the package discord at that version. The vendor publishes no digest, so the sha256 is recorded in SHA256SUMS
# the first time a version is seen and compared with the recorded one afterwards. The deb is not changed. It ends up in
# ~/.cache/discord-dl/out/. Register it with: SGL_REPREPRO_RELEASE=stable sgl-reprepro includedeb stable <deb>
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
. "$here/../../scripts/lib/vendor-deb.sh"
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done
args=(); for a in "$@"; do [ "$a" = --no-clean ] || args+=("$a"); done
set -- ${args[@]+"${args[@]}"}
if [ -n "${1:-}" ]; then
    version=$1
    url=https://dl.discordapp.net/apps/linux/$version/discord-$version.deb
else
    url=$(env -u LD_LIBRARY_PATH /usr/bin/curl -fsSIL -o /dev/null -w '%{url_effective}' 'https://discord.com/api/download?platform=linux&format=deb')
    version=$(printf '%s\n' "$url" | sed -n 's|.*/linux/x64/\([0-9][0-9.]*\)/.*|\1|p')
    [ -n "$version" ] || { echo "no version in $url" >&2; exit 1; }
fi
root=${XDG_CACHE_HOME:-$HOME/.cache}/discord-dl
mkdir -p "$root/dl" "$root/out"
file=discord_${version}_amd64.deb
echo "== $url"
vendor_download "$url" "$root/dl/$file"
vendor_verify "$root/dl/$file" discord "$version" "$here/SHA256SUMS"
cp -f "$root/dl/$file" "$root/out/$file"
dpkg-deb -f "$root/out/$file" Package Version Depends | cut -c1-160
echo "done: $root/out/$file"
