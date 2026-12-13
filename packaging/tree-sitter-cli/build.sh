#!/bin/bash
# Build the tree-sitter-cli deb from a tag of https://github.com/tree-sitter-cli/tree-sitter-cli. Suite: resolute.
#
# Usage: build.sh [--no-clean] [version]
#        build.sh                 ->  builds 0.27.2 with the debian/ in this directory
#        build.sh --no-clean      ->  keeps the work tree
#
# What it does:
#   1. downloads the GitHub archive of v<version> and checks it: the commit id embedded in the tarball must equal the commit
#      the tag points to (asked of the GitHub API, see scripts/lib/gh-public.sh);
#   2. builds with dpkg-buildpackage in an empty environment, with the Rust of Ubuntu (cargo and rustc from /usr/bin, not the rustup
#      one of the login shell), only the crate tree-sitter-cli, with the crates of Cargo.lock (--locked), fetched from crates.io
#      (the build needs the network; they are cached in ~/.cargo of the (container's) home).
# The version in debian/changelog must be <version>-...; bump the ~smallgearlab number there.
# The work tree is ~/.cache/tree-sitter-cli-dl/build/tree-sitter-cli-<version>/ (disposable); the deb lands in its parent.
set -euo pipefail
. "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../../scripts/lib/gh-public.sh"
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
version=${1:-0.27.2}
repo=tree-sitter/tree-sitter
dl=${XDG_CACHE_HOME:-$HOME/.cache}/tree-sitter-cli-dl/dl
root=${XDG_CACHE_HOME:-$HOME/.cache}/tree-sitter-cli-dl/build
work=$root/tree-sitter-cli-$version

if [ "$(sed -n '1s/^tree-sitter-cli (\([0-9.]*\)-.*/\1/p' "$here/debian/changelog")" != "$version" ]; then
    echo "debian/changelog does not start with tree-sitter-cli ($version-...)" >&2
    exit 1
fi
mkdir -p "$dl" "$root"

tarball=$dl/tree-sitter-cli-$version.tar.gz
[ -f "$tarball" ] || env -u LD_LIBRARY_PATH /usr/bin/curl -fsSL -o "$tarball" "https://github.com/$repo/archive/refs/tags/v$version.tar.gz"
# get-tar-commit-id stops reading after the header, so gzip gets SIGPIPE: not an error here.
embedded=$(set +o pipefail; gzip -dc "$tarball" | git get-tar-commit-id)
ref=$(ghapi "repos/$repo/git/ref/tags/v$version" '.object.type + " " + .object.sha')
if [ "${ref%% *}" = tag ]; then
    tagged=$(ghapi "repos/$repo/git/tags/${ref#* }" .object.sha)
else
    tagged=${ref#* }
fi
[ "$embedded" = "$tagged" ] || { echo "source tarball commit $embedded != tag commit $tagged" >&2; exit 1; }
echo "source ok: v$version = $tagged"

if [ "$noclean" = 0 ]; then rm -rf "$work"; fi
if [ ! -d "$work" ]; then
    mkdir -p "$work"
    tar -xzf "$tarball" -C "$work" --strip-components=1
fi
cp -f "$tarball" "$root/tree-sitter-cli_$version.orig.tar.gz"

rm -rf "$work/debian"
cp -a "$here/debian" "$work/debian"
cd "$work"
env -i \
    HOME="$HOME" LOGNAME="${LOGNAME:-$USER}" USER="${USER:-$LOGNAME}" LANG=C.UTF-8 TERM="${TERM:-dumb}" \
    PATH=/usr/sbin:/usr/bin:/sbin:/bin \
    DEB_BUILD_OPTIONS="nocheck parallel=$(nproc)" \
    dpkg-buildpackage -us -uc -b -nc
echo "debs are in $root"
