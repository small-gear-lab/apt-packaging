#!/bin/bash
# Rebuild software-properties (Ubuntu's 0.120.2) with software-properties-common no longer depending on packagekit,
# from this directory's debian/.
#
#   build.sh fetch [version]   download Ubuntu's source package of software-properties into ~/.cache/software-properties-dl/orig/
#                              (apt-get source, so it is verified through the archive's signed metadata)
#   build.sh build [version] [--no-clean]
#                              unpack the source afresh (or, with --no-clean, keep the work tree of the last build),
#                              put this directory's debian/ over its debian/ and build the debs
#
# The source is a native package: the tarball holds Ubuntu's debian/ too, and debian/ in this directory replaces it
# (Ubuntu's debian/ with one change: the packagekit dependencies move from software-properties-common to
# software-properties-gtk and -qt, which are the ones that use PackageKit). The work tree is thrown away on every build.
# The debs end up in ~/.cache/software-properties-dl/deb/build/. Suite: resolute. Add the ones that are needed with:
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
version=${2:-0.120.2}
dl=$HOME/.cache/software-properties-dl
orig=$dl/orig/software-properties_$version.tar.xz
bd=$dl/deb/build
work=$bd/software-properties-$version

case "$cmd" in
fetch)
    mkdir -p "$dl/orig"
    tmp=$(mktemp -d "$dl/fetch.XXXXXX")
    trap 'rm -rf "$tmp"' EXIT
    (cd "$tmp" && apt-get source --download-only software-properties)
    cp "$tmp"/software-properties_"$version".tar.xz "$orig"
    echo "source: $orig"
    ;;
build)
    [ -f "$orig" ] || { echo "run '$0 fetch $version' first" >&2; exit 1; }
    mkdir -p "$bd"
    if [ "$noclean" = 0 ]; then
        rm -rf "$work"
        mkdir -p "$work"
        tar -xJf "$orig" -C "$work" --strip-components=1
    fi
    rsync -a --delete "$here/debian/" "$work/debian/"
    cd "$work"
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
