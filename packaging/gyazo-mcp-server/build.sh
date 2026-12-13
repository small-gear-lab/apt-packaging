#!/bin/bash
# Build the gyazo-mcp-server deb from the release crate of https://crates.io/crates/gyazo-mcp-server. Suite: resolute.
#
# Usage: build.sh [--no-clean] [version]
#        build.sh                 ->  builds 0.9.0 with the debian/ in this directory
#        build.sh --no-clean      ->  keeps the work tree
#
# What it does:
#   1. downloads the crate <version> (the published source of the release; crates.io serves it as a .tar.gz) and checks it against the sha256
#      pinned below, which is the checksum of the crates.io index; the commit id that the crate records (.cargo_vcs_info.json) is the one of the
#      release tag (checked when the pin was made);
#   2. builds with dpkg-buildpackage in an empty environment, with the Rust of Ubuntu (cargo and rustc from /usr/bin, not the rustup
#      one of the login shell), with the crates of Cargo.lock (--locked), fetched from crates.io
#      (the build needs the network; they are cached in ~/.cargo of the (container's) home).
# The version in debian/changelog must be <version>-...; bump the ~smallgearlab number there.
# The work tree is ~/.cache/gyazo-mcp-server-dl/build/gyazo-mcp-server-<version>/ (disposable); the deb lands in its parent.
set -euo pipefail
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done
here=$(cd "$(dirname "$0")" && pwd)
noclean=0
args=()
for a in "$@"; do
    if [ "$a" = --no-clean ]; then noclean=1; else args+=("$a"); fi
done
set -- ${args[@]+"${args[@]}"}
version=${1:-0.9.0}
dl=${XDG_CACHE_HOME:-$HOME/.cache}/gyazo-mcp-server-dl/dl
root=${XDG_CACHE_HOME:-$HOME/.cache}/gyazo-mcp-server-dl/build
work=$root/gyazo-mcp-server-$version

if [ "$(sed -n '1s/^gyazo-mcp-server (\([0-9.]*\)-.*/\1/p' "$here/debian/changelog")" != "$version" ]; then
    echo "debian/changelog does not start with gyazo-mcp-server ($version-...)" >&2
    exit 1
fi
mkdir -p "$dl" "$root"

tarball=$dl/gyazo-mcp-server-$version.tar.gz
sha256=dfd989dcf80afd86b8af8e0de4c7c0b12f8c1bb5e23c8b3f1e86285b2d192d7a   # of 0.9.0; change it with the version
[ -f "$tarball" ] || env -u LD_LIBRARY_PATH /usr/bin/curl -fsSL -o "$tarball" "https://static.crates.io/crates/gyazo-mcp-server/gyazo-mcp-server-$version.crate"
echo "$sha256  $tarball" | sha256sum -c - || { rm -f "$tarball"; echo "sha256 of the crate differs from the pinned one" >&2; exit 1; }
echo "source ok: $version"

if [ "$noclean" = 0 ]; then rm -rf "$work"; fi
if [ ! -d "$work" ]; then
    mkdir -p "$work"
    tar -xzf "$tarball" -C "$work" --strip-components=1
fi
cp -f "$tarball" "$root/gyazo-mcp-server_$version.orig.tar.gz"

rm -rf "$work/debian"
cp -a "$here/debian" "$work/debian"
cd "$work"
env -i \
    HOME="$HOME" LOGNAME="${LOGNAME:-$USER}" USER="${USER:-$LOGNAME}" LANG=C.UTF-8 TERM="${TERM:-dumb}" \
    PATH=/usr/sbin:/usr/bin:/sbin:/bin \
    DEB_BUILD_OPTIONS="nocheck parallel=$(nproc)" \
    dpkg-buildpackage -us -uc -b -nc
echo "debs are in $root"
