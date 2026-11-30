#!/bin/bash
# Build Ubuntu's mutter with the input-method-v2 / virtual-keyboard-v1 patch (patches/) so that fcitx5's
# waylandim can talk to GNOME Shell's compositor.
#
#   build.sh build [ubuntu-version] [revision] [--no-clean]
#                              fetch Ubuntu's source of mutter <ubuntu-version> (default below), add the patches in
#                              patches/ to debian/patches/series, bump the changelog to
#                              <ubuntu-version>+smallgearlab<revision> (default revision: 1) and build the debs with
#                              dpkg-buildpackage (tests skipped). The debs end up in ~/.cache/mutter-dl/out/.
#                              --no-clean keeps the work tree of the last build of that version (and its compiled
#                              objects): use it only when nothing but debian/ metadata changed. Do not use it after
#                              a change to a patch: build fresh.
#   build.sh dev-patch         print where the patch series applies to the checked-out source and how to
#                              regenerate it (see the end of this comment)
#
# The work tree is ~/.cache/mutter-dl/deb/<ubuntu-version>/mutter-<upstream>/.
#
# Changing the patch: the editable tree is ~/.cache/mutter-dl/src/mutter-<upstream>/ (a git repository: one
# baseline commit with Ubuntu's source, one commit for the patch). Build it there with meson/ninja while
# developing (see docs/mutter-input-method.md), commit, then
#   git format-patch -1 --stdout > <this directory>/patches/0001-wayland-serve-input-method-v2-and-virtual-keyboard-v1.patch
#
# The build looks at the system's pkg-config directories only: a stray .pc in /usr/local (an old wayland-server.pc
# once hid the system's 1.24 there) must not leak into a package.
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
cmd=${1:-}
version=${2:-50.1-0ubuntu2.5}
revision=${3:-1}
upstream=${version%%-*}
root=$HOME/.cache/mutter-dl
work=$root/deb/$version
out=$root/out

case "$cmd" in
build) ;;
dev-patch)
    echo "patches: $here/patches/"
    echo "editable source: $root/src/mutter-$upstream (git repository)"
    exit 0 ;;
*) echo "usage: build.sh build [ubuntu-version] [revision] [--no-clean]   (see --help)" >&2; exit 2 ;;
esac

export PKG_CONFIG_LIBDIR=/usr/lib/x86_64-linux-gnu/pkgconfig:/usr/share/pkgconfig:/usr/lib/pkgconfig
export PKG_CONFIG_PATH=
export DEB_BUILD_OPTIONS="nocheck parallel=${JOBS:-8}"

if [ "$noclean" = 1 ] && [ -d "$work/mutter-$upstream" ]; then
    echo "keeping the work tree $work/mutter-$upstream"
else
    rm -rf "$work"
    mkdir -p "$work"
    (cd "$work" && apt-get source --no-install-recommends "mutter=$version")
fi

src=$work/mutter-$upstream
[ -d "$src/debian" ] || { echo "no source tree at $src" >&2; exit 1; }

# Our patches, after Ubuntu's, in series order.
mkdir -p "$src/debian/patches/small-gear-lab"
for p in "$here"/patches/*.patch; do
    name=small-gear-lab/$(basename "$p")
    cp "$p" "$src/debian/patches/$name"
    rg -qxF -- "$name" "$src/debian/patches/series" 2>/dev/null || echo "$name" >> "$src/debian/patches/series"
done

# The changelog: one entry for this build, unless the tree already carries it.
new_version=$version+smallgearlab$revision
if [ "$(dpkg-parsechangelog -l "$src/debian/changelog" -S Version)" != "$new_version" ]; then
    # dch warns and waits for RETURN when it has no name and address: give it the ones commits use here.
    (cd "$src" && DEBFULLNAME=marie-222 DEBEMAIL=289302950+marie-222@users.noreply.github.com \
        dch --newversion "$new_version" --distribution resolute --force-distribution \
        "Serve zwp_input_method_v2, zwp_input_popup_surface_v2 and zwp_virtual_keyboard_v1 to an external input method (fcitx5's waylandim); see packaging/mutter/patches/ in the small-gear-lab apt repository." < /dev/null)
fi

mkdir -p "$out"
cd "$src"
# The system's tools only: a python from ~/.local, pyenv or the like does not have python3-dbusmock, and meson
# insists on it (the tests are skipped, but meson checks before it knows).
PATH=/usr/sbin:/usr/bin:/sbin:/bin
export PATH
dpkg-buildpackage -b -uc -us -j"${JOBS:-8}" 2>&1 | tee "$root/log-deb-$new_version.txt"
cp -v "$work"/*.deb "$out"/
for d in "$out"/libmutter-18-0_"$new_version"_*.deb "$out"/mutter_"$new_version"_*.deb; do
    [ -f "$d" ] && dpkg-deb -f "$d" Package Version Depends | sed 's/^/  /'
done
echo "done: $out"
