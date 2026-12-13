#!/bin/bash
# Build v4l2loopback-dkms for the upstream release below, with the virtual camera set up. Suite: stable (see docs/README.md, "Several Ubuntu releases").
#
#   build.sh build [--no-clean]   download the release tarball of v4l2loopback <UPSTREAM> (default below) from GitHub,
#                                 check its sha256, put the DKMS source in usr/src/v4l2loopback-<upstream>/ and pack it
#                                 with the maintainer scripts of dh_dkms (the same ones Ubuntu's package has) and two
#                                 conffiles, /etc/modprobe.d/v4l2loopback.conf and /etc/modules-load.d/v4l2loopback.conf.
#                                 The version is <upstream>-1~smallgearlab<N> (N: REVISION in the environment, default 1),
#                                 which is higher than the archive's. The deb ends up in ~/.cache/v4l2loopback-dl/out/.
#                                 Nothing is compiled here: DKMS builds the module when the package is installed, for
#                                 every kernel that has headers, and again for each kernel installed later.
#                                 --no-clean is accepted and does nothing (there is nothing to keep).
#
# Why this exists: a module built from a source dropped in /usr/src by hand belongs to no package, so nothing keeps dkms
# installed and nothing says it is there across a release upgrade. As a package it moves with the repository.
# To go to a newer release: change UPSTREAM and SHA256 below (and the sha256 comes from the tarball of the tag).
# Add the deb with: SGL_REPREPRO_RELEASE=stable sgl-reprepro includedeb stable <deb>.
#
# Installing the package over a hand-made /usr/src/v4l2loopback-<upstream> replaces it. The module that runs stays
# until it is unloaded or the machine is restarted.
set -euo pipefail
# -h/--help: the comment at the top of this file, before anything else is read or done.
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done

here=$(cd "$(dirname "$0")" && pwd)
cmd=${1:-}
[ "$cmd" = build ] || { echo "usage: $0 build [--no-clean]   (see --help)" >&2; exit 2; }
upstream=${UPSTREAM:-0.15.4}
sha256=${SHA256:-21a17702648aa6a937b88a93bd71ef9f547815ead28719cafcfcc247396643dc}
revision=${REVISION:-1}
version="${upstream}-1~smallgearlab${revision}"

root=${XDG_CACHE_HOME:-$HOME/.cache}/v4l2loopback-dl
rm -rf "$root/work" "$root/out"
mkdir -p "$root/dl" "$root/work" "$root/out"

tarball=$root/dl/v4l2loopback-$upstream.tar.gz
if [ ! -f "$tarball" ]; then
    echo "##### fetching v$upstream"
    curl -fsSL -o "$tarball" "https://github.com/v4l2loopback/v4l2loopback/archive/refs/tags/v$upstream.tar.gz"
fi
echo "$sha256  $tarball" | sha256sum -c -

echo "##### unpacking"
tar -xzf "$tarball" -C "$root/work"
srcdir=$root/work/v4l2loopback-$upstream
[ -d "$srcdir" ] || { echo "no v4l2loopback-$upstream in the tarball" >&2; exit 1; }
sed -n "/^PACKAGE_VERSION=\"$upstream\"$/q0; \${q1}" "$srcdir/dkms.conf" \
    || { echo "dkms.conf does not say $upstream" >&2; exit 1; }

pkg=$root/work/pkg
dst=$pkg/usr/src/v4l2loopback-$upstream
install -d "$dst" "$pkg/usr/share/doc/v4l2loopback-dkms"
for f in Kbuild Makefile dkms.conf v4l2loopback.c v4l2loopback.h v4l2loopback_formats.h; do
    install -m 0644 "$srcdir/$f" "$dst/$f"
done
install -m 0644 "$srcdir/COPYING" "$pkg/usr/share/doc/v4l2loopback-dkms/copyright"
install -m 0644 "$srcdir/AUTHORS" "$srcdir/README.md" "$pkg/usr/share/doc/v4l2loopback-dkms/"
gzip -9n "$pkg/usr/share/doc/v4l2loopback-dkms/README.md"
install -d "$pkg/etc/modprobe.d" "$pkg/etc/modules-load.d" "$pkg/DEBIAN"
install -m 0644 "$here/files/etc/modprobe.d/v4l2loopback.conf" "$pkg/etc/modprobe.d/"
install -m 0644 "$here/files/etc/modules-load.d/v4l2loopback.conf" "$pkg/etc/modules-load.d/"
install -m 0644 "$here/files/DEBIAN/conffiles" "$pkg/DEBIAN/conffiles"
for s in postinst prerm; do
    sed "s/@UPSTREAM@/$upstream/g" "$here/files/DEBIAN/$s" > "$pkg/DEBIAN/$s"
    chmod 0755 "$pkg/DEBIAN/$s"
done

find "$pkg" -type d -exec chmod 0755 {} +
size=$(du -sk --exclude=DEBIAN "$pkg" | cut -f1)
sed -e "s/@VERSION@/$version/" -e "s/@SIZE@/$size/" "$here/files/DEBIAN/control.in" > "$pkg/DEBIAN/control"
(cd "$pkg" && find . -path ./DEBIAN -prune -o -type f -print | sed 's|^\./||' | LC_ALL=C sort | xargs md5sum > DEBIAN/md5sums)

echo "##### packing"
deb=$root/out/v4l2loopback-dkms_${version}_all.deb
dpkg-deb --root-owner-group -Zxz -b "$pkg" "$deb"
dpkg-deb -f "$deb" Package Version Depends
echo "done: $root/out"
