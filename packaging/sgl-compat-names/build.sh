#!/bin/bash
# Build sgl-compat-names: the names `bat` and `fd` for Ubuntu's `bat` and `fd-find`, which install `batcat` and `fdfind`. Suite: stable
# (Architecture: all; it depends only on the two Ubuntu packages, which every release has).
#
# Usage: build.sh [--no-clean]     (--no-clean is accepted and does nothing)
#
# No file of the two packages is changed or replaced: the package has symbolic links (/usr/bin/bat -> batcat, /usr/bin/fd -> fdfind, the
# man pages) and one small bash completion file for `bat` (the one of bat registers `batcat` only; the one of fd registers `fd`).
# The version is the one of the first entry of debian/changelog. The deb ends up in ~/.cache/sgl-compat-names-dl/out/.
set -euo pipefail
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done
here=$(cd "$(dirname "$0")" && pwd)
version=$(sed -n '1s/^sgl-compat-names (\(.*\)) .*/\1/p' "$here/debian/changelog")
[ -n "$version" ] || { echo "no version in debian/changelog" >&2; exit 1; }
root=${XDG_CACHE_HOME:-$HOME/.cache}/sgl-compat-names-dl
rm -rf "$root/work" "$root/out"
pkg=$root/work/pkg
mkdir -p "$pkg/DEBIAN" "$pkg/usr/bin" "$pkg/usr/share/man/man1" "$pkg/usr/share/bash-completion/completions" "$pkg/usr/share/doc/sgl-compat-names" "$root/out"
ln -s batcat "$pkg/usr/bin/bat"
ln -s fdfind "$pkg/usr/bin/fd"
ln -s batcat.1.gz "$pkg/usr/share/man/man1/bat.1.gz"
ln -s fdfind.1.gz "$pkg/usr/share/man/man1/fd.1.gz"
cat > "$pkg/usr/share/bash-completion/completions/bat" <<'COMP'
# bat is installed as batcat: its completion file registers that name only
. /usr/share/bash-completion/completions/batcat
complete -F _bat bat
COMP
cat > "$pkg/DEBIAN/control" <<CONTROL
Package: sgl-compat-names
Version: $version
Architecture: all
Maintainer: small-gear-lab <289302950+marie-222@users.noreply.github.com>
Section: utils
Priority: optional
Depends: bat, fd-find
Conflicts: fdclone, bacula-console-qt
Description: the names bat and fd for Ubuntu's bat and fd-find
 Ubuntu installs bat as /usr/bin/batcat and fd as /usr/bin/fdfind, because
 other packages ship programs of the names bat (bacula-console-qt) and fd
 (fdclone). This package adds /usr/bin/bat and /usr/bin/fd as links, and the
 matching man page links. It conflicts with the two packages that own those
 names.
CONTROL
gzip -9n -c "$here/debian/changelog" > "$pkg/usr/share/doc/sgl-compat-names/changelog.gz"
cat > "$pkg/usr/share/doc/sgl-compat-names/copyright" <<'COPY'
Copyright (c) 2026 Small Gear Lab
Copyright (c) 2026 Marie

Licensed under either of the Apache License, Version 2.0 (/usr/share/common-licenses/Apache-2.0) or the MIT license, at your option.
COPY
find "$pkg" -type d -exec chmod 0755 {} +
find "$pkg" -type f -exec chmod 0644 {} +
deb=$root/out/sgl-compat-names_${version}_all.deb
dpkg-deb --root-owner-group -Zxz -b "$pkg" "$deb"
dpkg-deb -f "$deb" Package Version Architecture Depends
echo "done: $deb"
