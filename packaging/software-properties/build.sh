#!/bin/bash
# Rebuild Ubuntu's software-properties with software-properties-common no longer depending on packagekit: the source of the
# archive of the release this runs in, debian/ of Ubuntu with one patch (packagekit-deps.patch) and one more entry in its changelog.
#
#   build.sh fetch [version]   download Ubuntu's source package of software-properties into ~/.cache/software-properties-dl/orig/
#                              (apt-get source, so it is verified through the archive's signed metadata); version: the one of
#                              the archive (0.120.2 in Ubuntu 26.04, 0.123 in 26.10) unless given
#   build.sh build [version] [--no-clean]
#                              unpack the source afresh (or, with --no-clean, keep the work tree of the last build), apply the
#                              patch to debian/control, add the entry of changelog-entry to debian/changelog, and build the debs
#
# The source is a native package: the tarball holds Ubuntu's debian/ too. The change is only in debian/control: the packagekit
# dependencies move from software-properties-common to software-properties-gtk and -qt, which are the ones that use PackageKit
# (packagekit-deps.patch; if it does not apply to a newer version, it is this one to rewrite). The version of the debs is
# <version>+smallgearlab1 on 26.04, <version>+smallgearlab<VERSION_ID>.1 on any other release (docs/README.md, "Version rules").
# The work tree is thrown away on every build. The debs end up in ~/.cache/software-properties-dl/deb/build/. Add the ones that are
# needed with:
#   sgl-reprepro includedeb resolute <build>/software-properties-common_<v>_all.deb <build>/python3-software-properties_<v>_all.deb
# (software-properties-common requires python3-software-properties of the same version.)
set -euo pipefail
# -h/--help: the comment at the top of this file, before anything else is read or done.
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
nc=()
[ "$noclean" = 1 ] && nc=(-nc)
cmd=${1:-}
# the newest version of the source in the archive of this release (the epoch and a revision would be cut off; the package is native)
archive_version() { apt-cache showsrc software-properties 2>/dev/null | awk '/^Version:/ { v = $2; sub(/^[0-9]+:/, "", v); print v }' | sort -V | tail -n 1; }
version=${2:-$(archive_version || true)}
if [ -z "$version" ]; then
    # a fresh container has no lists of the sources yet
    sudo apt-get update -qq
    version=$(archive_version || true)
fi
[ -n "$version" ] || { echo "no version of software-properties in the archive" >&2; exit 1; }
dl=${XDG_CACHE_HOME:-$HOME/.cache}/software-properties-dl
origdir=${XDG_DATA_HOME:-$HOME/.local/share}/sgl-packaging/$(. /etc/os-release && echo "$VERSION_CODENAME")/software-properties/orig   # the sources the debs are built from: not a cache
orig=$origdir/software-properties_$version.tar.xz
bd=$dl/deb/build
work=$bd/software-properties-$version

case "$cmd" in
fetch)
    mkdir -p "$origdir" "$dl"
    tmp=$(mktemp -d "$dl/fetch.XXXXXX")
    trap 'rm -rf "$tmp"' EXIT
    (cd "$tmp" && apt-get source --download-only software-properties)
    [ -f "$tmp/software-properties_$version.tar.xz" ] || { echo "no software-properties_$version.tar.xz after apt-get source: another version?" >&2; exit 1; }
    cp "$tmp"/software-properties_"$version".tar.xz "$orig"
    ls -l "$origdir"
    ;;
build)
    [ -f "$orig" ] || { echo "run '$0 fetch' first" >&2; exit 1; }
    mkdir -p "$bd"
    if [ "$noclean" = 0 ]; then
        rm -rf "$work"
        mkdir -p "$work"
        tar -xJf "$orig" -C "$work" --strip-components=1
        patch -d "$work" -p1 --no-backup-if-mismatch < "$here/packagekit-deps.patch"
        . /etc/os-release
        if [ "$VERSION_CODENAME" = resolute ]; then new="$version+smallgearlab1"; else new="$version+smallgearlab$VERSION_ID.1"; fi
        {
            echo "software-properties ($new) $VERSION_CODENAME; urgency=medium"
            echo
            cat "$here/changelog-entry"
            echo
            echo " -- marie-222 <289302950+marie-222@users.noreply.github.com>  Fri, 11 Dec 2026 12:40:00 +0900"
            echo
            cat "$work/debian/changelog"
        } > "$work/debian/changelog.new"
        mv "$work/debian/changelog.new" "$work/debian/changelog"
    fi
    cd "$work"
    # the build dependencies: this directory has no debian/control of its own, so nothing installed them
    if ! dpkg-checkbuilddeps 2>/dev/null; then
        sudo apt-get update -qq
        sudo apt-get build-dep -y ./
    fi
    # Start from an empty environment, like a real builder (no LD_RUN_PATH / PKG_CONFIG_PATH / /usr/local leaking in).
    env -i \
        HOME="$HOME" LOGNAME="${LOGNAME:-$USER}" USER="${USER:-$LOGNAME}" LANG=C.UTF-8 TERM="${TERM:-dumb}" \
        PATH=/usr/sbin:/usr/bin:/sbin:/bin \
        DEB_BUILD_OPTIONS="nocheck parallel=$(nproc)" \
        dpkg-buildpackage -us -uc -b -Pnocheck ${nc[@]+"${nc[@]}"}
    echo "debs are in $bd"
    ;;
*)
    echo "usage: $0 fetch|build [version] [--no-clean]" >&2
    exit 2
    ;;
esac
