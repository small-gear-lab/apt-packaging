#!/bin/bash
# Build the libinput-gestures deb from a tag of https://github.com/libinput-gestures/libinput-gestures. Suite: stable (Architecture: all, scripts only).
#
# Usage: build.sh [--no-clean] [version]
#        build.sh                 ->  builds 2.81 with the debian/ in this directory
#        build.sh --no-clean      ->  keeps the work tree
#
# What it does:
#   1. downloads the GitHub archive of the tag <version> and checks it: the commit id embedded in the tarball must equal the
#      commit the tag points to (asked of the GitHub API, see scripts/lib/gh-public.sh);
#   2. builds with dpkg-buildpackage in an empty environment. Nothing is compiled: `make install` (libinput-gestures-setup) copies
#      the Python and bash scripts, so the package is Architecture: all, the same whichever release builds it.
# The version in debian/changelog must be <version>-...; bump the ~smallgearlab number there.
# The work tree is ~/.cache/libinput-gestures-dl/build/libinput-gestures-<version>/ (disposable); the deb lands in its parent.
set -euo pipefail
. "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../../scripts/lib/gh-public.sh"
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
version=${1:-2.81}
repo=bulletmark/libinput-gestures
dl=${XDG_CACHE_HOME:-$HOME/.cache}/libinput-gestures-dl/dl
root=${XDG_CACHE_HOME:-$HOME/.cache}/libinput-gestures-dl/build
work=$root/libinput-gestures-$version

if [ "$(sed -n '1s/^libinput-gestures (\([0-9.]*\)-.*/\1/p' "$here/debian/changelog")" != "$version" ]; then
    echo "debian/changelog does not start with libinput-gestures ($version-...)" >&2
    exit 1
fi
mkdir -p "$dl" "$root"

tarball=$dl/libinput-gestures-$version.tar.gz
[ -f "$tarball" ] || env -u LD_LIBRARY_PATH /usr/bin/curl -fsSL -o "$tarball" "https://github.com/$repo/archive/refs/tags/$version.tar.gz"
# get-tar-commit-id stops reading after the header, so gzip gets SIGPIPE: not an error here.
embedded=$(set +o pipefail; gzip -dc "$tarball" | git get-tar-commit-id)
ref=$(ghapi "repos/$repo/git/ref/tags/$version" '.object.type + " " + .object.sha')
if [ "${ref%% *}" = tag ]; then
    tagged=$(ghapi "repos/$repo/git/tags/${ref#* }" .object.sha)
else
    tagged=${ref#* }
fi
[ "$embedded" = "$tagged" ] || { echo "source tarball commit $embedded != tag commit $tagged" >&2; exit 1; }
echo "source ok: $version = $tagged"

if [ "$noclean" = 0 ]; then rm -rf "$work"; fi
if [ ! -d "$work" ]; then
    mkdir -p "$work"
    tar -xzf "$tarball" -C "$work" --strip-components=1
fi
cp -f "$tarball" "$root/libinput-gestures_$version.orig.tar.gz"

rm -rf "$work/debian"
cp -a "$here/debian" "$work/debian"
cd "$work"
env -i \
    HOME="$HOME" LOGNAME="${LOGNAME:-$USER}" USER="${USER:-$LOGNAME}" LANG=C.UTF-8 TERM="${TERM:-dumb}" \
    PATH=/usr/sbin:/usr/bin:/sbin:/bin \
    DEB_BUILD_OPTIONS="nocheck parallel=$(nproc)" \
    dpkg-buildpackage -us -uc -b -nc
echo "debs are in $root"
