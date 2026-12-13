#!/bin/bash
# Build usbmuxd from a pinned commit of upstream's master, on top of Ubuntu's packaging. Suite: resolute.
#
# Usage: build.sh [--no-clean]
#        build.sh                 ->  builds the commit named below with the debian/ in this directory
#        build.sh --no-clean      ->  keeps the work tree (recompile only what changed)
#
# Why a snapshot: upstream's last release is 1.1.1 (2020), which is what Ubuntu ships; master is 89 commits ahead (Apple Silicon
# restore mode, new USB modes, crash and leak fixes, the fix of CVE-2025-66004 that Ubuntu carries as a patch). Until upstream tags
# a release again the package follows the head of master: upstream-watch (watch-local.yaml) says when master has moved.
#
# What it does:
#   1. fetches the tarball of the commit and checks it (scripts/lib/git-snapshot.sh: sha256 pin, commit id embedded in the tarball,
#      commit known to GitHub);
#   2. checks that the version of debian/changelog is <1.1.1>+git<committer date>.<7 characters of the commit>-<revision>;
#   3. applies the patches of debian/patches with quilt (stops at the first one that does not apply);
#   4. builds with dpkg-buildpackage in an empty environment. Build dependencies: sudo apt-get build-dep usbmuxd, and
#      libimobiledevice-glue-dev.
#
# The packaging (debian/) is Ubuntu's usbmuxd 1.1.1-7 with one patch left (the others are in upstream's master). To follow a newer
# commit: change commit, date and sha256 below (see scripts/lib/git-snapshot.sh), add an entry to debian/changelog with the new version.
# The work tree is ~/.cache/usbmuxd-dl/build/usbmuxd-<version>/ (disposable); the deb lands in its parent.
set -euo pipefail
. "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../../scripts/lib/gh-public.sh"
. "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../../scripts/lib/git-snapshot.sh"
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done

repo=libimobiledevice/usbmuxd
commit=78a75a31a6c016782a7aeb82cc14b331a7adbc83
date=20261125
sha256=4026b417ae50000ea9f885f66ccfb27a959d16ba1c4da3bd9595261afef12a60
base=1.1.1

here=$(cd "$(dirname "$0")" && pwd)
noclean=0
for a in "$@"; do [ "$a" = --no-clean ] && noclean=1; done
version=$base+git$date.${commit:0:7}
dl=${XDG_CACHE_HOME:-$HOME/.cache}/usbmuxd-dl/dl
root=${XDG_CACHE_HOME:-$HOME/.cache}/usbmuxd-dl/build
work=$root/usbmuxd-$version

if [ "$(sed -n '1s/^usbmuxd (\(.*\)-[^-]*) .*/\1/p' "$here/debian/changelog")" != "$version" ]; then
    echo "debian/changelog does not start with usbmuxd ($version-...)" >&2
    exit 1
fi
mkdir -p "$dl" "$root"

# 1. upstream source
tarball=$dl/usbmuxd-${commit:0:7}.tar.gz
out=$(snapshot_fetch "$repo" "$commit" "$sha256" "$tarball")
echo "$out"
[ "$(sed -n 's/^snapshot date: //p' <<<"$out")" = "$date" ] || { echo "the committer date of $commit is not $date" >&2; exit 1; }

if [ "$noclean" = 0 ]; then rm -rf "$work"; fi
if [ ! -d "$work" ]; then
    mkdir -p "$work"
    tar -xzf "$tarball" -C "$work" --strip-components=1
fi
cp -f "$tarball" "$root/usbmuxd_$version.orig.tar.gz"

# 2. build
rm -rf "$work/debian"
cp -a "$here/debian" "$work/debian"
cd "$work"
# apply the patches here and stop at the first one that does not apply (dpkg-source would skip them all without a word)
[ "$noclean" = 1 ] || rm -rf .pc
rc=0; QUILT_PATCHES=debian/patches quilt push -a || rc=$?
[ "$rc" = 0 ] || [ "$rc" = 2 ] || exit 1
env -i \
    HOME="$HOME" LOGNAME="${LOGNAME:-$USER}" USER="${USER:-$LOGNAME}" LANG=C.UTF-8 TERM="${TERM:-dumb}" \
    PATH=/usr/sbin:/usr/bin:/sbin:/bin \
    DEB_BUILD_OPTIONS="nocheck parallel=$(nproc)" \
    dpkg-buildpackage -us -uc -b -nc
echo "debs are in $root"
