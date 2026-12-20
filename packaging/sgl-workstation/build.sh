#!/bin/bash
# Build the metapackages of sgl-workstation: no files but their documentation, only Depends and Recommends, made from the lists
# `depends` and `recommends` of this directory. Suite: the repository of the release they are built for (not stable: they depend on
# packages of that repository).
#
# Usage: build.sh [--no-clean]     (--no-clean is accepted and does nothing)
#
# Four packages, from the marks in the lists (a name with no mark, `[desktop]`, `[wsl]`):
#   sgl-workstation-common    what every kind of machine needs (the names with no mark)
#   sgl-workstation-desktop   common + a native desktop: COSMIC, kernel modules, hardware   (Conflicts: sgl-workstation-wsl)
#   sgl-workstation-wsl       common + Ubuntu under WSL                                     (Conflicts: sgl-workstation-desktop)
#   sgl-workstation           the choice: Depends: sgl-workstation-desktop | sgl-workstation-wsl. apt takes the first one unless
#                             -wsl is installed or named (`apt install sgl-workstation-wsl sgl-workstation`), so a desktop that had the
#                             single package before upgrades to -desktop by itself.
# The four have the same version, the one of the first entry of debian/changelog (native: <list version>~smallgearlab<release>.<N>),
# and depend on each other in exactly that version. Change the list version there when `depends` or `recommends` changes.
# The debs end up in ~/.cache/sgl-workstation-dl/out/.
set -euo pipefail
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done
here=$(cd "$(dirname "$0")" && pwd)
version=$(sed -n '1s/^sgl-workstation (\(.*\)) .*/\1/p' "$here/debian/changelog")
[ -n "$version" ] || { echo "no version in debian/changelog" >&2; exit 1; }

# names <file> <mark>: the names of the list that carry the mark ("" = no mark), comma-separated
names() {
    sed 's/#.*//' "$1" | awk -v want="$2" 'NF {
            mark = ""
            if (NF > 2 || (NF == 2 && $2 !~ /^\[(desktop|wsl)\]$/)) { print "bad line: " $0 > "/dev/stderr"; exit 1 }
            if (NF == 2) mark = substr($2, 2, length($2) - 2)
            if (mark == want) print $1
        }' | LC_ALL=C sort -u | paste -sd, - | sed 's/,/, /g'
}
# every name once, whatever its mark
dupes=$(sed 's/#.*//' "$here/depends" "$here/recommends" | awk 'NF{print $1}' | LC_ALL=C sort | uniq -d)
[ -z "$dupes" ] || { echo "named twice in the lists: $dupes" >&2; exit 1; }

root=${XDG_CACHE_HOME:-$HOME/.cache}/sgl-workstation-dl
rm -rf "$root/work" "$root/out"
mkdir -p "$root/out"
maintainer='small-gear-lab <289302950+marie-222@users.noreply.github.com>'

# make <package> <Depends> <Recommends> <extra control lines> <short description> <long description>
make() {
    local p=$1 dep=$2 rec=$3 extra=$4 short=$5 long=$6
    local pkg=$root/work/$p doc=$root/work/$p/usr/share/doc/$p
    mkdir -p "$pkg/DEBIAN" "$doc"
    {
        echo "Package: $p"
        # one source for the four (packaging/sgl-workstation/own-build-deps, scripts/own-deps.py and release-plan.py know it by this name)
        [ "$p" = sgl-workstation ] || echo "Source: sgl-workstation"
        echo "Version: $version"
        echo "Architecture: all"
        echo "Maintainer: $maintainer"
        echo "Section: metapackages"
        echo "Priority: optional"
        [ -z "$dep" ] || echo "Depends: $dep"
        [ -z "$rec" ] || echo "Recommends: $rec"
        [ -z "$extra" ] || printf '%s\n' "$extra"
        echo "Description: $short"
        printf '%s\n' "$long" | fold -s -w 78 | sed 's/ *$//; s/^/ /'
    } > "$pkg/DEBIAN/control"
    gzip -9n -c "$here/debian/changelog" > "$doc/changelog.gz"
    cat > "$doc/copyright" <<'COPY'
Copyright (c) 2026 Small Gear Lab
Copyright (c) 2026 Marie

Licensed under either of the Apache License, Version 2.0 (/usr/share/common-licenses/Apache-2.0) or the MIT license, at your option.
COPY
    [ "$p" != sgl-workstation-common ] || install -m 0644 "$here/depends" "$here/recommends" "$doc/"
    find "$pkg" -type d -exec chmod 0755 {} +
    local deb=$root/out/${p}_${version}_all.deb
    dpkg-deb --root-owner-group -Zxz -b "$pkg" "$deb" >/dev/null
    echo "== $deb"
    dpkg-deb -f "$deb" Package Version Depends Recommends Conflicts | sed 's/^/   /'
}

common="sgl-workstation-common (= $version)"
join() { local out=""; for x in "$@"; do [ -z "$x" ] || out=${out:+$out, }$x; done; printf '%s' "$out"; }

make sgl-workstation-common \
    "$(names "$here/depends" "")" "$(names "$here/recommends" "")" "" \
    "what every machine of small-gear-lab needs" \
    "A metapackage: it has no files of its own. Its Depends are the packages of the small-gear-lab repositories and of Ubuntu that every kind of machine is set up with (native desktop and WSL), and its Recommends the ones from vendors and PPAs. The lists are in /usr/share/doc/sgl-workstation-common/; sgl-workstation-desktop and sgl-workstation-wsl add what only their kind of machine needs."
make sgl-workstation-desktop \
    "$(join "$common" "$(names "$here/depends" desktop)")" "$(names "$here/recommends" desktop)" "Conflicts: sgl-workstation-wsl" \
    "what a native desktop of small-gear-lab needs" \
    "A metapackage: sgl-workstation-common, and what only a machine that runs Ubuntu on its own hardware needs: the COSMIC desktop, kernel modules, devices and the desktop applications of vendors (lines marked [desktop] in the lists in /usr/share/doc/sgl-workstation-common/)."
make sgl-workstation-wsl \
    "$(join "$common" "$(names "$here/depends" wsl)")" "$(names "$here/recommends" wsl)" "Conflicts: sgl-workstation-desktop" \
    "what Ubuntu under WSL of small-gear-lab needs" \
    "A metapackage: sgl-workstation-common, and what only Ubuntu under the Windows Subsystem for Linux needs (lines marked [wsl] in the lists in /usr/share/doc/sgl-workstation-common/). No desktop, kernel module or device: Windows has those."
make sgl-workstation \
    "sgl-workstation-desktop (= $version) | sgl-workstation-wsl (= $version)" "" "" \
    "what this machine needs, as one package" \
    "A metapackage that chooses the kind of machine: sgl-workstation-desktop (a native desktop, the default) or sgl-workstation-wsl (Ubuntu under WSL; install it by name, with this package or before it). Both bring sgl-workstation-common."
echo "done: $root/out/"
