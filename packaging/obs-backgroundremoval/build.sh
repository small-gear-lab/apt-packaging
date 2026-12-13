#!/bin/bash
# Build obs-backgroundremoval (OBS Studio plugin that removes the background of a video source) for Ubuntu 26.04.
# Suite: resolute (1.4.1 is the release that the project marks as "Latest"; a pre-release goes to resolute-testing).
#
# Usage: build.sh [--no-clean] [version]
#        (--no-clean is accepted for the same interface as the other build.sh and changes nothing)
#        build.sh 1.4.1   ->  obs-backgroundremoval_1.4.1-1~smallgearlab1_amd64.deb in ~/.cache/obs-backgroundremoval-dl/out/
#
# What: the tarball of the tag <version> of https://github.com/royshil/obs-backgroundremoval is downloaded, checked against
# SHA256SUMS (the hash is recorded here: a new version needs its line), unpacked, given debian/ of this directory and built
# with dpkg-buildpackage. Upstream has no debian/ directory, and the .deb files of its releases are built for Debian forky and
# depend on libobs0t64 of Ubuntu, which cannot be installed together with the obs-studio package of the OBS Project (apt
# would remove obs-studio). This package depends on `obs-studio (>= 32) | libobs0t64` and is built against the headers of the
# OBS Studio of the OBS Project (33) when that is installed.
# The build needs: cmake ninja-build pkgconf libsimde-dev libopencv-dev libonnxruntime-dev libomp-dev, a libcurl4-*-dev
# that matches the installed libcurl4t64, and obs-studio (OBS Project) or libobs-dev. The models are part of the source.
set -euo pipefail
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done
args=()
for a in "$@"; do
    if [ "$a" = --no-clean ]; then echo "--no-clean: no effect" >&2; else args+=("$a"); fi
done
set -- ${args[@]+"${args[@]}"}

here=$(cd "$(dirname "$0")" && pwd)
version=${1:-1.4.1}
repo=royshil/obs-backgroundremoval
root=${XDG_CACHE_HOME:-$HOME/.cache}/obs-backgroundremoval-dl
origdir=${XDG_DATA_HOME:-$HOME/.local/share}/sgl-packaging/$(. /etc/os-release && echo "$VERSION_CODENAME")/obs-backgroundremoval/orig   # the sources the debs are built from: not a cache
rm -rf "$root/work" "$root/out"
mkdir -p "$origdir" "$root/work" "$root/out"

tar_name=obs-backgroundremoval-$version.tar.gz
orig=$origdir/obs-backgroundremoval_$version.orig.tar.gz
if [ ! -f "$orig" ]; then
    echo "##### downloading $tar_name"
    curl -fsSL -m 600 -o "$orig" "https://github.com/$repo/archive/refs/tags/$version.tar.gz"
fi
want=$(awk -v n="$tar_name" '$2 == n {print $1}' "$here/SHA256SUMS")
have=$(sha256sum "$orig" | cut -d' ' -f1)
[ -n "$want" ] || { echo "no line for $tar_name in SHA256SUMS; the download is $have" >&2; exit 1; }
[ "$want" = "$have" ] || { echo "sha256 mismatch for $tar_name: SHA256SUMS $want, download $have" >&2; exit 1; }
echo "sha256 ok: $have"

tree=$root/work/obs-backgroundremoval-$version
mkdir -p "$tree"
tar -xzf "$orig" -C "$tree" --strip-components=1
cp -r "$here/debian" "$tree/debian"
[ "$(sed -n '1s/^obs-backgroundremoval (\([^-]*\)-.*/\1/p' "$tree/debian/changelog")" = "$version" ] \
    || { echo "debian/changelog does not start with version $version" >&2; exit 1; }
ln -s "$orig" "$root/work/obs-backgroundremoval_$version.orig.tar.gz"

# The environment of a login shell can reach the build: LD_RUN_PATH (here /usr/local/lib) makes the linker add that RUNPATH
# to every module it links, which lintian refuses. The package is built with these variables unset.
echo "##### building"
(cd "$tree" && env -u LD_RUN_PATH -u LD_LIBRARY_PATH -u LIBRARY_PATH dpkg-buildpackage -us -uc -b)
cp "$root"/work/obs-backgroundremoval_"$version"-*_amd64.deb "$root/out/"
for d in "$root"/out/*.deb; do echo; dpkg-deb -f "$d" Package Version Depends | cut -c1-300; done
echo "done: $root/out"
