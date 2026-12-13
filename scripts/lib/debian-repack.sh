# Build a package of Debian's source (the orig tarball of the Debian pool, checked against a sha256, and the debian/
# directory of this repository, which is Debian's with our changes) for the Ubuntu release the host or the build
# container runs. Sourced by the build.sh of packaging/<source>/:
#
#   debrepack <source> <upstream version> <sha256 of the orig tarball> [--no-clean]
#
# The version in debian/changelog must start with <source> ([<epoch>:]<upstream version>-. The work tree is
# ~/.cache/<source>-dl/build/<source>-<upstream>/ and the debs land in ~/.cache/<source>-dl/build/. Build dependencies
# are not installed here (sudo apt-get build-dep ./ on the packaging directory, or scripts/build-in-release.sh).
# The orig tarball comes from the pool of Debian by default (<source>_<version>.orig.tar.xz); another place (the archive of a tag of
# the upstream) is given with DEBREPACK_ORIG_URL and DEBREPACK_ORIG_EXT (xz, gz, bz2: the name it is saved as). The sha256 is the pin
# in both cases.
# The patches of debian/patches are applied with quilt here, and the build stops at the first one that does not apply
# (dpkg-source would skip all of them without a word, see docs/onedrive-build.md).
. "$(dirname "${BASH_SOURCE[0]}")/download.sh"
debrepack() {
    local src=$1 up=$2 sha=$3; shift 3
    local noclean=0 a
    for a in "$@"; do [ "$a" = --no-clean ] && noclean=1; done
    local here; here=$(cd "$(dirname "${BASH_SOURCE[1]}")" && pwd)
    local root=${XDG_CACHE_HOME:-$HOME/.cache}/$src-dl dl work
    dl=$root/dl; work=$root/build/$src-$up
    if [ "$(sed -n "1s/^$src (\([0-9]\+:\)\{0,1\}\([^ -]*\)-.*/\2/p" "$here/debian/changelog")" != "$up" ]; then
        echo "debian/changelog does not start with $src ($up-...)" >&2; return 1
    fi
    mkdir -p "$dl" "$root/build"
    local ext=${DEBREPACK_ORIG_EXT:-xz}
    local url=${DEBREPACK_ORIG_URL:-https://deb.debian.org/debian/pool/main/${src:0:1}/$src/${src}_$up.orig.tar.xz}
    local tarball=$dl/${src}_$up.orig.tar.$ext
    [ -f "$tarball" ] || sgl_download "$url" "$tarball" || return 1
    if ! echo "$sha  $tarball" | sha256sum -c - ; then
        # GitHub's archives have no Content-Length, so a connection that ends early is not an error for curl and leaves a short file that
        # would fail here on every later run: drop it and fetch once more.
        echo "checksum mismatch: fetching $url again" >&2
        sgl_download_discard "$tarball"
        sgl_download "$url" "$tarball" || return 1
        echo "$sha  $tarball" | sha256sum -c - || { sgl_download_discard "$tarball"; return 1; }
    fi
    if [ "$noclean" = 0 ]; then rm -rf "$work"; fi
    if [ ! -d "$work" ]; then mkdir -p "$work"; tar -xf "$tarball" -C "$work" --strip-components=1; fi
    cp -f "$tarball" "$root/build/${src}_$up.orig.tar.$ext"
    rm -rf "$work/debian"; cp -a "$here/debian" "$work/debian"
    cd "$work" || return 1
    # a kept work tree (--no-clean) has its patches applied already, and .pc says so: quilt then answers 2 ("nothing to push")
    [ "$noclean" = 1 ] || rm -rf .pc
    if [ -s debian/patches/series ]; then
        local rc=0; QUILT_PATCHES=debian/patches quilt push -a || rc=$?
        [ "$rc" = 0 ] || [ "$rc" = 2 ] || return 1
    fi
    env -i HOME="$HOME" LOGNAME="${LOGNAME:-$(id -un)}" USER="${USER:-$(id -un)}" LANG=C.UTF-8 TERM="${TERM:-dumb}" \
        PATH=/usr/sbin:/usr/bin:/sbin:/bin DEB_BUILD_OPTIONS="nocheck parallel=$(nproc)" \
        dpkg-buildpackage -us -uc -b -nc || return 1
    echo "debs are in $root/build"
}
