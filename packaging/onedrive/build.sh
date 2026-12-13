#!/bin/bash
# Build the onedrive deb of a newer upstream release on top of Ubuntu's packaging. Suite: resolute.
#
# Usage: build.sh [--no-clean] [version]
#        build.sh                 ->  builds 2.5.12 with the debian/ in this directory
#        build.sh --no-clean      ->  keeps the work tree (recompile only what changed)
#
# What it does:
#   1. downloads the upstream source of v<version> and checks it: the commit id embedded in the GitHub tarball
#      must equal the commit the tag points to (asked of the GitHub API, see scripts/lib/gh-public.sh);
#   2. applies the patches of debian/patches with quilt (stops at the first one that does not apply);
#   3. builds with dpkg-buildpackage in an empty environment (the login shell exports LD_RUN_PATH & co, which
#      leak a RUNPATH into the binaries). The build needs ldc and the other build dependencies of debian/control:
#      sudo apt-get build-dep onedrive (or install them by hand).
#
# The packaging (debian/) is Ubuntu's onedrive 2.5.10-1 (three patches: the version taken from debian/changelog,
# documentation paths, version-check notifications off). The version in debian/changelog must match <version>;
# bump the ~smallgearlab number there. The binary reports the version of debian/changelog (v2.5.11-1~smallgearlab1).
# The work tree is ~/.cache/onedrive-dl/build/onedrive-<version>/ (disposable); the deb lands in its parent.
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
version=${1:-2.5.12}
dl=${XDG_CACHE_HOME:-$HOME/.cache}/onedrive-dl/dl
root=${XDG_CACHE_HOME:-$HOME/.cache}/onedrive-dl/build
work=$root/onedrive-$version

if [ "$(sed -n '1s/^onedrive (\([0-9.]*\)-.*/\1/p' "$here/debian/changelog")" != "$version" ]; then
    echo "debian/changelog does not start with onedrive ($version-...)" >&2
    exit 1
fi
mkdir -p "$dl" "$root"

# 1. upstream source
tarball=$dl/onedrive-$version.tar.gz
[ -f "$tarball" ] || env -u LD_LIBRARY_PATH /usr/bin/curl -fsSL -o "$tarball" \
    "https://github.com/abraunegg/onedrive/archive/refs/tags/v$version.tar.gz"
# get-tar-commit-id stops reading after the header, so gzip gets SIGPIPE: not an error here.
embedded=$(set +o pipefail; gzip -dc "$tarball" | git get-tar-commit-id)
ref=$(ghapi "repos/abraunegg/onedrive/git/ref/tags/v$version" '.object.type + " " + .object.sha')
if [ "${ref%% *}" = tag ]; then
    tagged=$(ghapi "repos/abraunegg/onedrive/git/tags/${ref#* }" .object.sha)
else
    tagged=${ref#* }
fi
if [ "$embedded" != "$tagged" ]; then
    echo "source tarball commit $embedded != tag commit $tagged" >&2
    exit 1
fi
echo "source ok: v$version = $tagged"

if [ "$noclean" = 0 ]; then rm -rf "$work"; fi
if [ ! -d "$work" ]; then
    mkdir -p "$work"
    tar -xzf "$tarball" -C "$work" --strip-components=1
fi
# the quilt format wants the orig tarball beside the work tree
cp -f "$tarball" "$root/onedrive_$version.orig.tar.gz"

# 2. build
rm -rf "$work/debian"
cp -a "$here/debian" "$work/debian"
cd "$work"
# dpkg-source --before-build applies the patches only if the first one applies cleanly: when it does not (upstream
# edited the lines around it), it takes the patches for applied and skips ALL of them, without a word. So apply them
# here, and stop at the first one that does not apply.
[ "$noclean" = 1 ] || rm -rf .pc
rc=0; QUILT_PATCHES=debian/patches quilt push -a || rc=$?
[ "$rc" = 0 ] || [ "$rc" = 2 ] || exit 1
env -i \
    HOME="$HOME" LOGNAME="${LOGNAME:-$USER}" USER="${USER:-$LOGNAME}" LANG=C.UTF-8 TERM="${TERM:-dumb}" \
    PATH=/usr/sbin:/usr/bin:/sbin:/bin \
    DEB_BUILD_OPTIONS="nocheck parallel=$(nproc)" \
    dpkg-buildpackage -us -uc -b -nc
echo "debs are in $root"
