#!/bin/bash
# Build the git deb from a tag of https://github.com/git/git (the tags are v<version>, e.g. v2.56.1). Suite: resolute.
#
# Usage: build.sh [--no-clean] [version]
#        build.sh                 ->  builds 2.56.1 with the debian/ in this directory
#        build.sh --no-clean      ->  keeps the work tree
#
# The debian/ of this directory is the one of Ubuntu's git (1:2.53.0-1ubuntu1.2) without its patches, put on the new upstream version.
# The patches of Ubuntu are fixes of security problems that the new upstream contains; check this again against the next version
# (the patches are in the source package of Ubuntu: apt-get source git) before building a version that is not 2.56.x.
# Tests are not run (DEB_BUILD_OPTIONS=nocheck): they need a long time and a lot of tools; the binaries are tried by hand.
#
# What it does:
#   1. downloads the GitHub archive of the tag <version> and checks it: the commit id embedded in the tarball must equal the commit
#      the tag points to (asked of the GitHub API, see scripts/lib/gh-public.sh);
#   2. builds with dpkg-buildpackage in an empty environment (the upstream has no debian/).
# The version in debian/changelog must be <version>-...; bump the ~smallgearlab number there.
# The work tree is ~/.cache/git-dl/build/git-<version>/ (disposable); the deb lands in its parent.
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
version=${1:-2.56.1}
repo=git/git
dl=${XDG_CACHE_HOME:-$HOME/.cache}/git-dl/dl
root=${XDG_CACHE_HOME:-$HOME/.cache}/git-dl/build
work=$root/git-$version

if [ "$(sed -n '1s/^git (1:\([0-9.]*\)-.*/\1/p' "$here/debian/changelog")" != "$version" ]; then
    echo "debian/changelog does not start with git (1:$version-...)" >&2
    exit 1
fi
mkdir -p "$dl" "$root"

tarball=$dl/git-$version.tar.gz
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
echo "source ok: $version = $tagged"

if [ "$noclean" = 0 ]; then rm -rf "$work"; fi
if [ ! -d "$work" ]; then
    mkdir -p "$work"
    tar -xzf "$tarball" -C "$work" --strip-components=1
fi
cp -f "$tarball" "$root/git_$version.orig.tar.gz"

rm -rf "$work/debian"
cp -a "$here/debian" "$work/debian"
cd "$work"
env -i \
    HOME="$HOME" LOGNAME="${LOGNAME:-$USER}" USER="${USER:-$LOGNAME}" LANG=C.UTF-8 TERM="${TERM:-dumb}" \
    PATH=/usr/sbin:/usr/bin:/sbin:/bin \
    DEB_BUILD_OPTIONS="nocheck parallel=$(nproc)" \
    dpkg-buildpackage -us -uc -b -nc
echo "debs are in $root"
