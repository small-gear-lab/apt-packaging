#!/bin/bash
# Build golang-go, golang-src, golang-doc, golang-any and golang (the packages that name "the Go of the distribution") from the source
# package golang-defaults of an Ubuntu series that is ahead of this one (default: stonking, 2:1.27~1: they point at golang-1.27-*),
# for the Ubuntu release the script runs on. Suite: the repository of the release. Build packaging/golang first.
#
# Usage: build.sh [--no-clean] [series] [version]
#        build.sh                 ->  2:1.27~1 of stonking
#
# Downloads golang-defaults_<version>.dsc and the tarball it names from archive.ubuntu.com, checks the sha256 of the tarball against the
# dsc (the dsc itself is recorded in SHA256SUMS the first time), writes a changelog entry <version>~smallgearlab<VERSION_ID>.1 for the
# codename of the machine, and builds with dpkg-buildpackage in an empty environment. The debs land in ~/.cache/golang-defaults-dl/build/.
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
version=${2:-2:1.27~1}
upstream=${version#*:}            # 1.27~1: the file names have no epoch
base=http://archive.ubuntu.com/ubuntu/pool/main/g/golang-defaults
dl=${XDG_CACHE_HOME:-$HOME/.cache}/golang-defaults-dl/dl
root=${XDG_CACHE_HOME:-$HOME/.cache}/golang-defaults-dl/build
. /etc/os-release
mkdir -p "$dl" "$root"

dsc=golang-defaults_$upstream.dsc
[ -f "$dl/$dsc" ] || env -u LD_LIBRARY_PATH /usr/bin/curl -fsSL -o "$dl/$dsc" "$base/$dsc"
awk '/^Checksums-Sha256:/{f=1;next} /^[A-Z]/{f=0} f{print $1, $3}' "$dl/$dsc" > "$dl/$dsc.sums"
[ -s "$dl/$dsc.sums" ] || { echo "no Checksums-Sha256 in $dsc" >&2; exit 1; }
while read -r sum name; do
    [ -f "$dl/$name" ] || env -u LD_LIBRARY_PATH /usr/bin/curl -fsSL -o "$dl/$name" "$base/$name"
    echo "$sum  $dl/$name" | sha256sum -c --quiet - || { echo "sha256 of $name is not the one in the dsc" >&2; exit 1; }
    echo "ok: $name"
done < "$dl/$dsc.sums"
sum=$(sha256sum "$dl/$dsc" | cut -d' ' -f1)
touch "$here/SHA256SUMS"
rec=$(awk -v v="$version" '$2 == v { print $1 }' "$here/SHA256SUMS")
if [ -n "$rec" ]; then
    [ "$rec" = "$sum" ] || { echo "the dsc of $version changed: recorded $rec, now $sum" >&2; exit 1; }
    echo "dsc is the one recorded for $version"
else
    printf '%s  %s\n' "$sum" "$version" >> "$here/SHA256SUMS"
    echo "recorded the sha256 of the dsc of $version (first use): $sum"
fi

if [ "$noclean" = 0 ]; then rm -rf "$root/golang-defaults-$upstream"; fi
cd "$root"
if [ ! -d "golang-defaults-$upstream" ]; then
    cp -f "$dl"/golang-defaults_"$upstream".tar.xz "$dl/$dsc" .
    dpkg-source -x "$dsc"
fi
cd "golang-defaults-$upstream"
new="$version~smallgearlab$VERSION_ID.1"
first=$(sed -n 1p debian/changelog)
if [[ "$first" != "golang-defaults ($new) "* ]]; then
    {
        printf 'golang-defaults (%s) %s; urgency=medium\n\n' "$new" "$VERSION_CODENAME"
        printf '  * Rebuild of the source package of Ubuntu stonking (%s) for Ubuntu %s: golang-go and friends point at golang-1.27.\n\n' "$version" "$VERSION_ID"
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
