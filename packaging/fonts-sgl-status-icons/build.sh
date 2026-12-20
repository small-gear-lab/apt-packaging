#!/bin/bash
# Build the fonts-sgl-status-icons .deb (the SGL Status Icons font used by kitty's sgl__program_status_symbol).
# Suite: stable (Architecture: all, a font: the same deb for every release).
#
# Usage: build.sh [--regen] [--no-clean] [version] [debian-revision]
#        (--no-clean is accepted for the same interface as the other build.sh and changes nothing)
#        build.sh                     ->  fonts-sgl-status-icons_1.0.0-2_all.deb
#        build.sh --regen 1.0.1 1     ->  redo outline/ from src/ first (needs inkscape)
#
# src/*.svg      the drawings (viewBox 0 0 100 100, black fill/stroke). Edit these.
# outline/*.svg  the same with strokes turned into outlines, because fontforge ignores strokes.
#                Committed, so building needs only fontforge; --regen redoes them with inkscape.
# Glyph list and metrics: build-font.py. Output goes to ~/.cache/fonts-sgl-status-icons-build/.
set -euo pipefail
# -h/--help: the comment at the top of this file, before anything else is read or done.
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done
# --no-clean: accepted so that every build.sh takes it, and a no-op here: the font is made again every time, it is quick.
args=()
for a in "$@"; do
    if [ "$a" = --no-clean ]; then echo "--no-clean: no effect (nothing to keep)" >&2; else args+=("$a"); fi
done
set -- ${args[@]+"${args[@]}"}

here=$(cd "$(dirname "$0")" && pwd)
regen=0
if [ "${1:-}" = "--regen" ]; then regen=1; shift; fi
version=${1:-1.0.0}
revision=${2:-2}
pkg=fonts-sgl-status-icons
work=${XDG_CACHE_HOME:-$HOME/.cache}/$pkg-build
maintainer='small-gear-lab <289302950+marie-222@users.noreply.github.com>'

if [ "$regen" = 1 ]; then
    echo "== outlines (inkscape)"
    for svg in "$here"/src/*.svg; do
        inkscape "$svg" --actions="select-all:all;object-to-path;object-stroke-to-path;export-filename:$here/outline/$(basename "$svg" .svg)-outline.svg;export-do"
    done
fi

echo "== font (fontforge)"
rm -rf "$work"
mkdir -p "$work/root/DEBIAN" "$work/root/usr/share/fonts/truetype/sgl-status-icons" "$work/root/usr/share/doc/$pkg"
fontforge -lang=py -script "$here/build-font.py" "$here/outline" \
    "$work/root/usr/share/fonts/truetype/sgl-status-icons/SglStatusIcons-Regular.ttf" "$version" 2>&1 | rg -v '^(PythonUI_Init|copyUIMethodsToBaseTable|Program root|Copyright|License|Version|Based on)' || true

cat > "$work/root/usr/share/doc/$pkg/copyright" <<COPY
Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/
Upstream-Name: fonts-sgl-status-icons
Source: https://github.com/small-gear-lab/apt-packaging

Files: *
Copyright: 2026 Small Gear Lab
           2026 Marie
License: MIT or Apache-2.0
 The glyphs and the font built from them are licensed under either of MIT or
 Apache-2.0, at your option, like the rest of the repository they come from.
 .
 On Debian systems the text of the Apache License 2.0 is in
 /usr/share/common-licenses/Apache-2.0. The MIT License is below.
 .
$(sed -e 's/^$/./' -e 's/^/ /' "$here/../../LICENSE-MIT")
COPY

cat > "$work/root/usr/share/doc/$pkg/README.Debian" <<README
fonts-sgl-status-icons
----------------------
Family "SGL Status Icons" (private use area, Nerd Fonts leaves U+E900-E9FF free):
  U+E900  pause (idle)        U+E901  moon and z (idle, alternative)        U+E902  hand (blocked)
Used from kitty.conf with the local option of the small-gear-lab kitty package, e.g.
  sgl__program_status_symbol idle U+E900 #d9bf6a SGL Status Icons
A running kitty keeps the old font in memory: restart it after upgrading this package.
README

cat > "$work/changelog" <<LOG
$pkg ($version-$revision) resolute; urgency=medium

  * License the drawings and the font under MIT OR Apache-2.0 like the
    rest of the repository: machine-readable debian/copyright with the MIT
    text, and the license in the name table of the font.

 -- $maintainer  $(date -R)

$pkg (1.0.0-1) resolute; urgency=medium

  * Glyphs for the sgl__program_status_symbol option of the kitty
    package: pause, moon and z, hand.

 -- $maintainer  Wed, 04 Nov 2026 11:28:00 +0900
LOG
gzip -9n -c "$work/changelog" > "$work/root/usr/share/doc/$pkg/changelog.Debian.gz"
rm "$work/changelog"

size=$(du -sk "$work/root/usr" | cut -f1)
cat > "$work/root/DEBIAN/control" <<CTRL
Package: $pkg
Version: $version-$revision
Section: fonts
Priority: optional
Architecture: all
Multi-Arch: foreign
Installed-Size: $size
Maintainer: $maintainer
Description: status icons for kitty's program status (SGL Status Icons)
 A tiny font with the glyphs drawn for the sgl__program_status_symbol
 option of the small-gear-lab kitty package. Same box as Symbols Nerd
 Font Mono, in the private use area U+E900-E9FF.
CTRL

find "$work/root" -type d -exec chmod 755 {} +
find "$work/root/usr" -type f -exec chmod 644 {} +
deb="$work/${pkg}_${version}-${revision}_all.deb"
dpkg-deb --root-owner-group --build "$work/root" "$deb"
dpkg-deb -c "$deb"
echo "built $deb"
