#!/bin/bash
# Build the ios-webkit-debug-proxy deb from a tag of https://github.com/google/ios-webkit-debug-proxy. Suite: resolute.
#
# Usage: build.sh [--no-clean] [version]
#        build.sh                 ->  builds 1.9.3 with the debian/ in this directory
#        build.sh --no-clean      ->  keeps the work tree
#
# What it does:
#   1. downloads the GitHub archive of the tag v<version> and checks it against the sha256 pinned below;
#   2. builds with dpkg-buildpackage in an empty environment (autoreconf, then the usual configure and make), against the libimobiledevice,
#      libplist and libusbmuxd of Ubuntu (not the 1.3.0 that was built by hand in /usr/local).
# The version in debian/changelog must be <version>-...; bump the ~smallgearlab number there and the sha256 below.
# The work tree is ~/.cache/ios-webkit-debug-proxy-dl/build/ios-webkit-debug-proxy-<version>/ (disposable); the deb lands in its parent.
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
version=${1:-1.9.3}
dl=${XDG_CACHE_HOME:-$HOME/.cache}/ios-webkit-debug-proxy-dl/dl
root=${XDG_CACHE_HOME:-$HOME/.cache}/ios-webkit-debug-proxy-dl/build
work=$root/ios-webkit-debug-proxy-$version

if [ "$(sed -n '1s/^ios-webkit-debug-proxy (\([0-9.]*\)-.*/\1/p' "$here/debian/changelog")" != "$version" ]; then
    echo "debian/changelog does not start with ios-webkit-debug-proxy ($version-...)" >&2
    exit 1
fi
mkdir -p "$dl" "$root"

tarball=$dl/ios-webkit-debug-proxy-$version.tar.gz
sha256=799477f40f5429a8355641a80f4ba6f415cfc8b3af6a86ba4fd448cdf9be30a1   # of 1.9.3; change it with the version
[ -f "$tarball" ] || env -u LD_LIBRARY_PATH /usr/bin/curl -fsSL -o "$tarball" "https://github.com/google/ios-webkit-debug-proxy/archive/refs/tags/v$version.tar.gz"
echo "$sha256  $tarball" | sha256sum -c - || { rm -f "$tarball"; echo "sha256 of the archive differs from the pinned one" >&2; exit 1; }
echo "source ok: $version"

if [ "$noclean" = 0 ]; then rm -rf "$work"; fi
if [ ! -d "$work" ]; then
    mkdir -p "$work"
    tar -xzf "$tarball" -C "$work" --strip-components=1
fi
cp -f "$tarball" "$root/ios-webkit-debug-proxy_$version.orig.tar.gz"

rm -rf "$work/debian"
cp -a "$here/debian" "$work/debian"
cd "$work"
env -i \
    HOME="$HOME" LOGNAME="${LOGNAME:-$USER}" USER="${USER:-$LOGNAME}" LANG=C.UTF-8 TERM="${TERM:-dumb}" \
    PATH=/usr/sbin:/usr/bin:/sbin:/bin \
    DEB_BUILD_OPTIONS="nocheck parallel=$(nproc)" \
    dpkg-buildpackage -us -uc -b -nc
echo "debs are in $root"
