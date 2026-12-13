#!/bin/bash
# Take the .deb of Obsidian as it is, from the releases of https://github.com/obsidianmd/obsidian-releases. Suite: stable.
#
# Usage: build.sh [--no-clean] [version]
#        build.sh                 ->  the latest release
#        build.sh 1.15.1          ->  that release
#
# Fetches obsidian_<version>_amd64.deb, checks it is the package obsidian at that version and that its sha256 is the digest GitHub
# reports for the asset, and records the sha256 in SHA256SUMS. The deb is not changed. It ends up in ~/.cache/obsidian-dl/out/.
# Register it with: SGL_REPREPRO_RELEASE=stable sgl-reprepro includedeb stable <deb>
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
. "$here/../../scripts/lib/gh-public.sh"
. "$here/../../scripts/lib/vendor-deb.sh"
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done
args=(); for a in "$@"; do [ "$a" = --no-clean ] || args+=("$a"); done
set -- ${args[@]+"${args[@]}"}
repo=obsidianmd/obsidian-releases
if [ -n "${1:-}" ]; then tag=v$1; else tag=$(ghapi "repos/$repo/releases/latest" .tag_name); fi
version=${tag#v}
asset=obsidian_${version}_amd64.deb
digest=$(ghapi "repos/$repo/releases/tags/$tag" ".assets[] | select(.name==\"$asset\") | .digest")
[ -n "$digest" ] || { echo "no asset $asset (with a digest) in $tag" >&2; exit 1; }
root=${XDG_CACHE_HOME:-$HOME/.cache}/obsidian-dl
mkdir -p "$root/dl" "$root/out"
echo "== $asset"
ghdl "$repo" "$tag" "$asset" "$root/dl/$asset"
vendor_verify "$root/dl/$asset" obsidian "$version" "$here/SHA256SUMS" "${digest#sha256:}"
cp -f "$root/dl/$asset" "$root/out/$asset"
dpkg-deb -f "$root/out/$asset" Package Version Depends | cut -c1-160
echo "done: $root/out/$asset"
