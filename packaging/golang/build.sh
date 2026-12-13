#!/bin/bash
# Build the Go toolchain (golang-1.27-go, golang-1.27-src, golang-1.27-doc, golang-1.27) from the source package of Debian, for the
# Ubuntu release the script runs on (a backport: Ubuntu 26.04 has Go 1.26, Debian's unstable has the latest 1.27). Suite: the
# repository of the release.
#
# Usage: build.sh [--no-clean] [debian version]
#        build.sh                 ->  1.27.5-1
#
# What it does:
#   1. downloads golang-1.27_<version>.dsc and the files it names from deb.debian.org, and checks the sha256 of each against the dsc
#      (the dsc itself is recorded in SHA256SUMS the first time a version is seen);
#   2. unpacks it (dpkg-source), writes a changelog entry for this release: <version>~smallgearlab<VERSION_ID>.1 with the codename of
#      the machine (so a container of another release gives the version of that release), installs the build dependencies
#      (golang-1.26-go bootstraps the build) and builds with dpkg-buildpackage in an empty environment, without the test suite.
# The work tree is ~/.cache/golang-dl/build/ (disposable); the debs land there.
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
debver=${1:-1.27.5-1}
upstream=${debver%-*}
base=https://deb.debian.org/debian/pool/main/g/golang-1.27
dl=${XDG_CACHE_HOME:-$HOME/.cache}/golang-dl/dl
root=${XDG_CACHE_HOME:-$HOME/.cache}/golang-dl/build
. /etc/os-release
mkdir -p "$dl" "$root"

dsc=golang-1.27_$debver.dsc
[ -f "$dl/$dsc" ] || env -u LD_LIBRARY_PATH /usr/bin/curl -fsSL -o "$dl/$dsc" "$base/$dsc"
# the files the dsc names, with their sha256
awk '/^Checksums-Sha256:/{f=1;next} /^[A-Z]/{f=0} f{print $1, $3}' "$dl/$dsc" > "$dl/$dsc.sums"
[ -s "$dl/$dsc.sums" ] || { echo "no Checksums-Sha256 in $dsc" >&2; exit 1; }
while read -r sum name; do
    [ -f "$dl/$name" ] || env -u LD_LIBRARY_PATH /usr/bin/curl -fsSL -o "$dl/$name" "$base/$name"
    echo "$sum  $dl/$name" | sha256sum -c --quiet - || { echo "sha256 of $name is not the one in the dsc" >&2; exit 1; }
    echo "ok: $name"
done < "$dl/$dsc.sums"
# the dsc itself: trust on first use
sum=$(sha256sum "$dl/$dsc" | cut -d' ' -f1)
touch "$here/SHA256SUMS"
rec=$(awk -v v="$debver" '$2 == v { print $1 }' "$here/SHA256SUMS")
if [ -n "$rec" ]; then
    [ "$rec" = "$sum" ] || { echo "the dsc of $debver changed: recorded $rec, now $sum" >&2; exit 1; }
    echo "dsc is the one recorded for $debver"
else
    printf '%s  %s\n' "$sum" "$debver" >> "$here/SHA256SUMS"
    echo "recorded the sha256 of the dsc of $debver (first use): $sum"
fi

# the orig tarball is the one of go.dev, repacked: its content must be the content of the tarball that go.dev publishes
gosum=$(env -u LD_LIBRARY_PATH /usr/bin/curl -fsSL 'https://go.dev/dl/?mode=json&include=all' | python3 -c "
import json,sys
for r in json.load(sys.stdin):
    for f in r['files']:
        if f['filename'] == 'go$upstream.src.tar.gz': print(f['sha256'])")
if [ -n "$gosum" ]; then
    env -u LD_LIBRARY_PATH /usr/bin/curl -fsSL -o "$dl/go$upstream.src.tar.gz" "https://go.dev/dl/go$upstream.src.tar.gz"
    echo "$gosum  $dl/go$upstream.src.tar.gz" | sha256sum -c --quiet - && echo "ok: go$upstream.src.tar.gz is the file go.dev publishes"
    a=$(xz -dc "$dl/golang-1.27_$upstream.orig.tar.xz" | tar -t | sed 's|^[^/]*/||' | LC_ALL=C sort | sha256sum | cut -c1-16)
    b=$(gzip -dc "$dl/go$upstream.src.tar.gz" | tar -t | sed 's|^[^/]*/||' | LC_ALL=C sort | sha256sum | cut -c1-16)
    [ "$a" = "$b" ] && echo "ok: the orig tarball has the same file list as go.dev's" || echo "note: the file list of the orig tarball differs from go.dev's ($a vs $b); Debian removes some files"
fi

if [ "$noclean" = 0 ]; then rm -rf "$root/golang-1.27-$upstream"; fi
cd "$root"
if [ ! -d "golang-1.27-$upstream" ]; then
    cp -f "$dl"/golang-1.27_"$upstream".orig.tar.xz "$dl"/golang-1.27_"$debver".debian.tar.xz "$dl/$dsc" .
    dpkg-source -x "$dsc"
fi
cd "golang-1.27-$upstream"
version="$debver~smallgearlab$VERSION_ID.1"
first=$(sed -n 1p debian/changelog)
if [[ "$first" != "golang-1.27 ($version) "* ]]; then
    {
        printf 'golang-1.27 (%s) %s; urgency=medium\n\n' "$version" "$VERSION_CODENAME"
        printf '  * Rebuild of the source package of Debian (%s) for Ubuntu %s, bootstrapped with the Go of Ubuntu.\n\n' "$debver" "$VERSION_ID"
        printf ' -- small-gear-lab <289302950+marie-222@users.noreply.github.com>  %s\n\n' "$(date -R)"
        cat debian/changelog
    } > debian/changelog.new && mv debian/changelog.new debian/changelog
fi
sudo apt-get update
sudo apt-get build-dep -y ./
env -i \
    HOME="$HOME" LOGNAME="${LOGNAME:-$USER}" USER="${USER:-$LOGNAME}" LANG=C.UTF-8 TERM="${TERM:-dumb}" \
    PATH=/usr/sbin:/usr/bin:/sbin:/bin \
    DEB_BUILD_OPTIONS="nocheck parallel=$(nproc)" \
    dpkg-buildpackage -us -uc -b -nc
echo "debs are in $root"
