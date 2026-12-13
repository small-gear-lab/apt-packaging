#!/bin/bash
# Make debian/patches/<n>-align-with-the-other-applications.patch (and the series) of an application (<n>: after its other patches, which are applied first): its Cargo.lock with the crates that it can have in the version that most of the other
# applications use (so that their compiled crates are shared: cargo's hash of a crate includes the versions of every crate below it).
#
#   scripts/align-lock.sh <packaging-directory> [<version>]       e.g. packaging/storytold-filmcraft
#
# Unpacks the orig, asks scripts/align-lock.py which crates to move (newer, compatible, used by the other applications of the storytold family), moves them with `cargo update --precise`
# (the network: the only step that needs it) and writes the difference of the two Cargo.lock as the patch. What cargo cannot move (a crate of another repository that
# asks for ~2.3, or a pinned =x.y.z) is left and listed. Run it again after the other applications have moved; build.sh applies the patch in fetch, crates and build.
set -euo pipefail
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done
[ $# -ge 1 ] || { echo "usage: $0 <packaging-directory> [<version>]   (see --help)" >&2; exit 2; }
here=$(cd "$(dirname "$0")/.." && pwd)
dir=$(cd "$1" && pwd)
app=$(basename "$dir")
name=${app#storytold-}
codename=${SGL_CODENAME:-$(. /etc/os-release && echo "$VERSION_CODENAME")}
origdir=${XDG_DATA_HOME:-$HOME/.local/share}/sgl-packaging/$codename/$app/orig
orig=$(ls "$origdir"/$name-${2:-*}.tar.gz | sort -V | tail -n 1)
. "$here/scripts/lib/rust.sh"
export PATH="$(sgl_rust_bin):$PATH"
tmp=$(mktemp -d "${XDG_CACHE_HOME:-$HOME/.cache}/align-lock.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
tar -xzf "$orig" -C "$tmp"
tree=$(echo "$tmp"/*/)
cd "$tree"
# the other patches of the application first (effectcraft has one that puts every dependency on craft-libs at one revision): this one goes on top of them
others=0
for p in "$dir"/debian/patches/*.patch; do
    [ -e "$p" ] || continue
    case "$p" in *-align-with-the-other-applications.patch) continue ;; esac
    patch -p1 -s --no-backup-if-mismatch < "$p"
    others=$((others + 1))
done
cp Cargo.lock Cargo.lock.orig
plan() { python3 -I "$here/scripts/align-lock.py" "$codename" Cargo.lock "$(dirname "$origdir")/crates"; }
# a move can make another possible (a crate that cargo moved with it), and one that failed can be possible after the others: until nothing more changes
for pass in 1 2 3; do
    before=$(sha256sum Cargo.lock | cut -c1-16)
    while read -r n old new rest; do
        case "$n" in \#*|"") continue ;; esac
        cargo update -p "$n@$old" --precise "$new" >/dev/null 2>&1 || true
    done < <(plan)
    [ "$(sha256sum Cargo.lock | cut -c1-16)" != "$before" ] || break
done
left=$(plan | sed '/^#/d')
mkdir -p "$dir/debian/patches"
rm -f "$dir"/debian/patches/*-align-with-the-other-applications.patch
patch=$dir/debian/patches/$(printf '%04d' $((others + 1)))-align-with-the-other-applications.patch
{
    echo "Description: the crates of Cargo.lock in the version that the other applications use"
    echo " Made by scripts/align-lock.sh (cargo update --precise, from the versions in the crate lists of the other storytold applications); build.sh applies it to Cargo.lock"
    echo " in fetch, crates and build, so that the compiled crates are shared with them. Not moved (cargo cannot, or no other application uses a newer one): $(echo "$left" | rg -c . || echo 0)."
    echo "Forwarded: not-needed"
    echo
    diff -u --label a/Cargo.lock --label b/Cargo.lock Cargo.lock.orig Cargo.lock || true
} > "$patch"
(cd "$dir/debian/patches" && ls ./*.patch | sed "s|^\./||" | sort > series)
echo "$(rg -c '^\+version' "$patch") crates moved; $(echo "$left" | rg -c . || echo 0) left: $patch"
[ -z "$left" ] || echo "$left" | sed 's/^/  left: /'
