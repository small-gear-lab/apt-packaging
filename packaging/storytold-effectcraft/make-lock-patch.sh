#!/bin/bash
# Make debian/patches/0001-one-craft-libs-revision.patch (and the series): every dependency of effectcraft on storytold/craft-libs at the same revision.
#
#   make-lock-patch.sh [version]
#
# effectcraft names a revision of craft-libs for each of its crates, and the crates of craft-libs name others: the lock has the same crate (name and version) from several revisions,
# which `cargo vendor` refuses (and which cannot be a crate package). All the dependencies go to the newest revision that the Cargo.toml files name (the one that has all the others
# as ancestors in craft-libs: nothing moves back); the alias craft-audio-markers of crates/media, which was the same crate at an older revision, goes (its use is craft_audio::wav_markers,
# which has no feature); the lock is made again by cargo (the network). The patch is the difference of the Cargo.toml files, the Cargo.lock and that one source file.
# Needs the orig of the version (it takes the tag tarball when there is none: `build.sh fetch` checks it against the tag). Run again when effectcraft has a new version.
set -euo pipefail
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done
here=$(cd "$(dirname "$0")" && pwd)
version=${1:-0.25.1}
codename=${SGL_CODENAME:-$(. /etc/os-release && echo "$VERSION_CODENAME")}
origdir=${XDG_DATA_HOME:-$HOME/.local/share}/sgl-packaging/$codename/storytold-effectcraft/orig
orig=$origdir/effectcraft-$version.tar.gz
mkdir -p "$origdir"
[ -f "$orig" ] || env -u LD_LIBRARY_PATH /usr/bin/curl -fsSL -o "$orig" "https://github.com/storytold/effectcraft/archive/refs/tags/v$version.tar.gz"
. "$here/../../scripts/lib/rust.sh"
export PATH="$(sgl_rust_bin):$PATH"
tmp=$(mktemp -d "${XDG_CACHE_HOME:-$HOME/.cache}/make-lock-patch.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
tar -xzf "$orig" -C "$tmp"
cd "$tmp"/effectcraft-*/
git init -q . && git add -A && git -c user.name=x -c user.email=x@x commit -q -m base
env -u LD_LIBRARY_PATH git clone -q --bare --filter=blob:none https://github.com/storytold/craft-libs "$tmp/craft-libs.git"
pins() { rg --no-filename -o 'craft-libs[^\n]*rev = "[0-9a-f]{40}"' --glob Cargo.toml . | rg -o '[0-9a-f]{40}' | sort -u; }
mapfile -t revs < <(pins)
newest=
for r in "${revs[@]}"; do
    ok=1
    for o in "${revs[@]}"; do git -C "$tmp/craft-libs.git" merge-base --is-ancestor "$o" "$r" 2>/dev/null || ok=0; done
    [ "$ok" = 1 ] && newest=$r
done
[ -n "$newest" ] || { echo "none of the ${#revs[@]} revisions of craft-libs has all the others as ancestors" >&2; exit 1; }
echo "${#revs[@]} revisions of craft-libs; the newest: ${newest:0:7}"
python3 -I "$here/unify-craft-libs-revs.py" . "$newest"
sed -i '/^craft-audio-markers = { package = "craft-audio"/d' crates/media/Cargo.toml
sed -i 's/^use craft_audio_markers::wav_markers as shared;/use craft_audio::wav_markers as shared;/' crates/media/src/wav_markers.rs
! rg -q 'craft_audio_markers|craft-audio-markers' --glob '!Cargo.lock' . || { echo "craft-audio-markers is still used" >&2; exit 1; }
cargo metadata --format-version 1 >/dev/null
left=$(pins | rg -v "^$newest\$" || true)
[ -z "$left" ] || { echo "other revisions of craft-libs are left in the Cargo.toml files: $left" >&2; exit 1; }
mkdir -p "$here/debian/patches"
patch=$here/debian/patches/0001-one-craft-libs-revision.patch
{
    echo "Description: every dependency on storytold/craft-libs at one revision (${newest:0:7}), and no alias of an older craft-audio"
    echo " Made by make-lock-patch.sh. The lock had the same craft-libs crate (name and version) from several revisions: cargo vendor refuses that, and it cannot be one crate package."
    echo " The alias craft-audio-markers of crates/media was craft-audio at an older revision, for wav_markers; that module has no feature, so craft_audio::wav_markers is the same."
    echo "Forwarded: not-needed"
    echo
    git diff
} > "$patch"
(cd "$here/debian/patches" && ls ./*.patch | sed "s|^\./||" | sort > series)
echo "$(rg -c '^diff --git' "$patch") files: $patch"
