#!/bin/bash
# Build the metapackage sgl-workstation: no files but its documentation, only Depends and Recommends, made from the lists
# `depends` and `recommends` of this directory. Suite: the repository of the release it is built for (not stable: it depends on
# packages of that repository).
#
# Usage: build.sh [--no-clean]     (--no-clean is accepted and does nothing)
#
# The version is the one of the first entry of debian/changelog (native: <list version>~smallgearlab<release>.<N>); change the
# list version there when `depends` or `recommends` changes. The deb ends up in ~/.cache/sgl-workstation-dl/out/.
set -euo pipefail
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done
here=$(cd "$(dirname "$0")" && pwd)
version=$(sed -n '1s/^sgl-workstation (\(.*\)) .*/\1/p' "$here/debian/changelog")
[ -n "$version" ] || { echo "no version in debian/changelog" >&2; exit 1; }
names() { sed 's/#.*//' "$1" | awk 'NF{print $1}' | LC_ALL=C sort -u | paste -sd, - | sed 's/,/, /g'; }
depends=$(names "$here/depends")
recommends=$(names "$here/recommends")

root=${XDG_CACHE_HOME:-$HOME/.cache}/sgl-workstation-dl
rm -rf "$root/work" "$root/out"
pkg=$root/work/pkg
mkdir -p "$pkg/DEBIAN" "$pkg/usr/share/doc/sgl-workstation" "$root/out"
cat > "$pkg/DEBIAN/control" <<CONTROL
Package: sgl-workstation
Version: $version
Architecture: all
Maintainer: small-gear-lab <289302950+marie-222@users.noreply.github.com>
Section: metapackages
Priority: optional
Depends: $depends
Recommends: $recommends
Description: what this machine needs, as one package
 A metapackage: it has no files of its own. Its Depends are the packages of the
 small-gear-lab repositories and of Ubuntu that the machine is set up with, and
 its Recommends the ones from vendors and PPAs. The lists are in
 /usr/share/doc/sgl-workstation/.
CONTROL
install -m 0644 "$here/depends" "$here/recommends" "$pkg/usr/share/doc/sgl-workstation/"
gzip -9n -c "$here/debian/changelog" > "$pkg/usr/share/doc/sgl-workstation/changelog.gz"
cat > "$pkg/usr/share/doc/sgl-workstation/copyright" <<'COPY'
Copyright (c) 2026 Small Gear Lab
Copyright (c) 2026 Marie

Licensed under either of the Apache License, Version 2.0 (/usr/share/common-licenses/Apache-2.0) or the MIT license, at your option.
COPY
find "$pkg" -type d -exec chmod 0755 {} +
deb=$root/out/sgl-workstation_${version}_all.deb
dpkg-deb --root-owner-group -Zxz -b "$pkg" "$deb"
dpkg-deb -f "$deb" Package Version Architecture
echo "done: $deb"
