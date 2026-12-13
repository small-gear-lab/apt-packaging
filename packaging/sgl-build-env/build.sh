#!/bin/bash
# Build the metapackages of the development files that this machine keeps for building packages natively: sgl-build-env and one sgl-build-env-<group> for each
# file in groups/. Suite: the repository of the release it is built for (the names of the development packages differ between releases).
#
# Usage: build.sh [--no-clean]     (--no-clean is accepted and does nothing)
#
# groups/<name> lists development packages, one per line (# starts a comment). sgl-build-env-<name> Depends on them; sgl-build-env Depends on every
# sgl-build-env-<name>. No files but the documentation. The version is the one of the first entry of debian/changelog (all of them have it). The debs
# end up in ~/.cache/sgl-build-env-dl/out/.
set -euo pipefail
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done
here=$(cd "$(dirname "$0")" && pwd)
version=$(sed -n '1s/^sgl-build-env (\(.*\)) .*/\1/p' "$here/debian/changelog")
[ -n "$version" ] || { echo "no version in debian/changelog" >&2; exit 1; }
names() { sed 's/#.*//' "$1" | awk 'NF{print $1}' | LC_ALL=C sort -u | paste -sd, - | sed 's/,/, /g'; }
root=${XDG_CACHE_HOME:-$HOME/.cache}/sgl-build-env-dl
rm -rf "$root/work" "$root/out"
mkdir -p "$root/out"

mk() {   # mk <package> <depends> <summary> <description> [docfile...]
    local name=$1 depends=$2 summary=$3 text=$4; shift 4
    local pkg=$root/work/$name
    mkdir -p "$pkg/DEBIAN" "$pkg/usr/share/doc/$name"
    cat > "$pkg/DEBIAN/control" <<CONTROL
Package: $name
Source: sgl-build-env
Version: $version
Architecture: all
Maintainer: small-gear-lab <289302950+marie-222@users.noreply.github.com>
Section: metapackages
Priority: optional
Depends: $depends
Description: $summary
 $text
CONTROL
    local f; for f in "$@"; do install -m 0644 "$f" "$pkg/usr/share/doc/$name/"; done
    gzip -9n -c "$here/debian/changelog" > "$pkg/usr/share/doc/$name/changelog.gz"
    cat > "$pkg/usr/share/doc/$name/copyright" <<'COPY'
Copyright (c) 2026 Small Gear Lab
Copyright (c) 2026 Marie

Licensed under either of the Apache License, Version 2.0 (/usr/share/common-licenses/Apache-2.0) or the MIT license, at your option.
COPY
    find "$pkg" -type d -exec chmod 0755 {} +
    dpkg-deb --root-owner-group -Zxz -b "$pkg" "$root/out/${name}_${version}_all.deb" >/dev/null
    echo "built $name"
}

all=""
for g in "$here"/groups/*; do
    n=$(basename "$g")
    mk "sgl-build-env-$n" "$(names "$g")" "development files for building: $n" \
       "A metapackage: its Depends are the development packages that this machine keeps for building packages natively, for the group $n. The list, and why they are there, is in /usr/share/doc/sgl-build-env-$n/$n." "$g"
    all="$all${all:+, }sgl-build-env-$n"
done
mk sgl-build-env "$all" "development files this machine keeps for native builds" \
   "A metapackage: it depends on every sgl-build-env-<group>, which hold the development packages that were installed by hand, grouped by what needs them."
ls -1 "$root/out"
