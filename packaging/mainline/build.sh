#!/bin/bash
# Build the mainline deb from a tag of https://github.com/bkw777/mainline (the tags are v<version>, e.g. v1.4.15). Suite: resolute.
#
# Usage: build.sh [--no-clean] [version]
#        build.sh                 ->  builds 1.4.15 with the debian/ in this directory
#        build.sh --no-clean      ->  keeps the work tree
#
# Written in Vala (valac, GTK 3, VTE): no network is needed for the build itself. The upstream Makefile makes debian/control and
# debian/copyright from debian/*.src: ours are the same files twice (nothing to substitute), or the Makefile would put its own in.
#
# What it does:
#   1. downloads the GitHub archive of the tag <version> and checks it: the commit id embedded in the tarball must equal the commit
#      the tag points to (asked of the GitHub API, see scripts/lib/gh-public.sh);
#   2. builds with dpkg-buildpackage in an empty environment (valac, make; the upstream debian/ is replaced by the one of this directory).
# The version in debian/changelog must be <version>-...; bump the ~smallgearlab number there.
# The work tree is ~/.cache/mainline-dl/build/mainline-<version>/ (disposable); the deb lands in its parent.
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
version=${1:-1.4.15}
repo=bkw777/mainline
dl=${XDG_CACHE_HOME:-$HOME/.cache}/mainline-dl/dl
root=${XDG_CACHE_HOME:-$HOME/.cache}/mainline-dl/build
work=$root/mainline-$version

if [ "$(sed -n '1s/^mainline (\([0-9.]*\)-.*/\1/p' "$here/debian/changelog")" != "$version" ]; then
    echo "debian/changelog does not start with mainline ($version-...)" >&2
    exit 1
fi
mkdir -p "$dl" "$root"

tarball=$dl/mainline-$version.tar.gz
[ -f "$tarball" ] || env -u LD_LIBRARY_PATH /usr/bin/curl -fsSL -o "$tarball" "https://github.com/$repo/archive/refs/tags/v$version.tar.gz"
# get-tar-commit-id stops reading after the header, so gzip gets SIGPIPE: not an error here.
embedded=$(set +o pipefail; gzip -dc "$tarball" | git get-tar-commit-id)
ref=$(ghapi "repos/$repo/git/ref/tags/v$version" '.object.type + " " + .object.sha')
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
cp -f "$tarball" "$root/mainline_$version.orig.tar.gz"

rm -rf "$work/debian"
cp -a "$here/debian" "$work/debian"
cd "$work"
env -i \
    HOME="$HOME" LOGNAME="${LOGNAME:-$USER}" USER="${USER:-$LOGNAME}" LANG=C.UTF-8 TERM="${TERM:-dumb}" \
    PATH=/usr/sbin:/usr/bin:/sbin:/bin \
    DEB_BUILD_OPTIONS="nocheck parallel=$(nproc)" \
    dpkg-buildpackage -us -uc -b -nc
echo "debs are in $root"
