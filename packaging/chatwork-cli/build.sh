#!/bin/bash
# Build the chatwork-cli deb from a commit of https://github.com/small-gear-lab/chatwork-cli. Suite: resolute.
#
# Usage: build.sh [--no-clean] [commit]
#        build.sh                 ->  builds COMMIT below with the debian/ in this directory
#        build.sh --no-clean      ->  keeps the work tree (cargo's target/ stays: only what changed is compiled)
#
# What it does:
#   1. downloads the GitHub archive of the commit and checks it: the commit id embedded in the tarball must be the one
#      asked for (upstream has no tags yet, so the version is Cargo.toml's plus the date of the snapshot and the short commit id; the date
#      has to grow with every new snapshot, because the short id does not sort);
#   2. builds with dpkg-buildpackage in an empty environment, with the Rust of Ubuntu (cargo, rustc from /usr/bin), not the
#      rustup one of the login shell. The crates are fetched from crates.io as Cargo.lock says (--locked), so the build
#      needs the network; they are cached in ~/.cargo of the (container's) home.
# The version in debian/changelog must be <Cargo.toml's>+git<date>.<short commit>-1~...; bump the ~smallgearlab number there.
# The work tree is ~/.cache/chatwork-cli-dl/build/chatwork-cli-<upstream version>/ (disposable); the deb lands in its parent.
set -euo pipefail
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
commit=${1:-3c34d8e41458526ed2fbf85802981abf578abafd}
repo=small-gear-lab/chatwork-cli

# the changelog says which commit and which date it is
upstream=$(sed -n '1s/^chatwork-cli (\(.*\)-[^-]*).*/\1/p' "$here/debian/changelog")
short=${upstream##*.}
[ "${commit#"$short"}" != "$commit" ] || { echo "debian/changelog says commit $short, the commit asked for is $commit" >&2; exit 1; }
dl=${XDG_CACHE_HOME:-$HOME/.cache}/chatwork-cli-dl/dl
root=${XDG_CACHE_HOME:-$HOME/.cache}/chatwork-cli-dl/build
work=$root/chatwork-cli-$upstream
mkdir -p "$dl" "$root"

tarball=$dl/chatwork-cli-$commit.tar.gz
[ -f "$tarball" ] || env -u LD_LIBRARY_PATH /usr/bin/curl -fsSL -o "$tarball" "https://github.com/$repo/archive/$commit.tar.gz"
# get-tar-commit-id stops reading after the header, so gzip gets SIGPIPE: not an error here.
embedded=$(set +o pipefail; gzip -dc "$tarball" | git get-tar-commit-id)
[ "$embedded" = "$commit" ] || { echo "source tarball commit $embedded != $commit" >&2; exit 1; }
echo "source ok: $commit"

if [ "$noclean" = 0 ]; then rm -rf "$work"; fi
if [ ! -d "$work" ]; then
    mkdir -p "$work"
    tar -xzf "$tarball" -C "$work" --strip-components=1
fi
cp -f "$tarball" "$root/chatwork-cli_$upstream.orig.tar.gz"
cargo_ver=$(sed -n 's/^version = "\(.*\)"/\1/p' "$work/Cargo.toml" | sed -n '1p')
[ "${upstream%%+*}" = "$cargo_ver" ] || { echo "Cargo.toml says $cargo_ver, debian/changelog $upstream" >&2; exit 1; }

rm -rf "$work/debian"
cp -a "$here/debian" "$work/debian"
cd "$work"
env -i \
    HOME="$HOME" LOGNAME="${LOGNAME:-$USER}" USER="${USER:-$LOGNAME}" LANG=C.UTF-8 TERM="${TERM:-dumb}" \
    PATH=/usr/sbin:/usr/bin:/sbin:/bin \
    DEB_BUILD_OPTIONS="nocheck parallel=$(nproc)" \
    dpkg-buildpackage -us -uc -b -nc
echo "debs are in $root"
