#!/bin/bash
# Assemble the orig tarball of obs-studio <version> for a version that the PPA of the OBS project has not published an orig for.
#
# Usage: assemble-orig.sh <version> <output .tar.gz> [<expected tree digest>]
#
# What is in it (the same as the PPA's orig: checked for 33.0.2 by content, see docs/obs-studio-build.md):
#   1. the upstream tag <version> with its submodules (obs-browser, obs-websocket, libdshowcapture), as the tag pins them. The tag's
#      commit is checked against GitHub (scripts/lib/gh-public.sh);
#   2. build_dependencies/cef_binary_<n>_linux_x86_64: the CEF binary distribution that build-aux/com.obsproject.Studio.json of that tag names
#      (url and sha256 are read from it), with `strip --strip-unneeded` applied to libcef.so;
#   3. build_dependencies/aja: the AJA NTV2 SDK, as it is in the orig of 33.0.2 (pinned below). It does not change with OBS's patch releases.
# The tarball itself is not byte-for-byte reproducible between machines (tar, gzip and strip differ by version), so what is checked is its content:
# the "tree digest" is the sha256 of the list of git's own object ids of the source files (submodules included) and of the sha256 of every file
# of build_dependencies (libcef.so left out: the sha256 of the CEF archive covers it, and strip's output depends on its version), and of its
# symbolic links. The third argument is the digest that must come out; without it the digest is only printed.
# Work files are in ~/.cache/obs-studio-dl/assemble (kept, so a second run is quick), downloads in ~/.cache/obs-studio-dl/dl.
set -euo pipefail
export LC_ALL=C   # the order of sort (and so the tree digest) must not depend on the locale
. "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../../scripts/lib/gh-public.sh"
. "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../../scripts/lib/download.sh"
[ $# -ge 2 ] || { sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 1; }
version=$1
out=$(readlink -f "$2")
expected=${3:-}

aja_orig_url=https://ppa.launchpadcontent.net/obsproject/obs-studio/ubuntu/pool/main/o/obs-studio/obs-studio_33.0.2.orig.tar.gz
aja_orig_sha=45de0a4d5742066ecc3101888c1b10f9da92aac49758c82ba455458adf7159cf

repo=obsproject/obs-studio
root=${XDG_CACHE_HOME:-$HOME/.cache}/obs-studio-dl
dl=$root/dl
work=$root/assemble/$version
mkdir -p "$dl" "$root/assemble"
rm -rf "$work"; mkdir -p "$work/stage/build_dependencies"

# 1. source
git clone -q --depth 1 --branch "$version" --recurse-submodules --shallow-submodules "https://github.com/$repo.git" "$work/src"
head=$(git -C "$work/src" rev-parse HEAD)
ref=$(ghapi "repos/$repo/git/ref/tags/$version" '.object.type + " " + .object.sha')
if [ "${ref%% *}" = tag ]; then tagged=$(ghapi "repos/$repo/git/tags/${ref#* }" .object.sha); else tagged=${ref#* }; fi
[ "$head" = "$tagged" ] || { echo "clone is at $head, the tag $version is $tagged" >&2; exit 1; }
echo "source ok: $version = $head"

# 2. CEF
read -r cef_url cef_sha < <(jq -r '[.. | objects | select(.url? // "" | test("cef_binary_[0-9]+_linux_x86_64")) | .url, .sha256] | .[0:2] | @tsv' "$work/src/build-aux/com.obsproject.Studio.json")
[ -n "$cef_url" ] && [ -n "$cef_sha" ] || { echo "no CEF url in build-aux/com.obsproject.Studio.json" >&2; exit 1; }
cef=$dl/$(basename "$cef_url")
[ -f "$cef" ] || sgl_download "$cef_url" "$cef"
echo "$cef_sha  $cef" | sha256sum -c - >&2
tar -xJf "$cef" -C "$work/stage/build_dependencies"
cefdir=$(find "$work/stage/build_dependencies" -maxdepth 1 -name 'cef_binary_*' -printf '%f')
strip --strip-unneeded "$work/stage/build_dependencies/$cefdir/Release/libcef.so"
echo "CEF ok: $cefdir ($cef_url)"

# 3. AJA SDK
aja=$dl/obs-studio_33.0.2.orig.tar.gz
[ -f "$aja" ] || sgl_download "$aja_orig_url" "$aja"
echo "$aja_orig_sha  $aja" | sha256sum -c - >&2
tar -xzf "$aja" -C "$work/stage/build_dependencies" --strip-components=2 obs-studio/build_dependencies/aja
echo "AJA ok: from the orig of 33.0.2"

# 4. the content check, then the tarball
tree=$({
    git -C "$work/src" ls-files -s --recurse-submodules
    (cd "$work/stage" && find . -type f ! -name libcef.so -print0 | sort -z | xargs -0 sha256sum && find . -type l -printf '%p -> %l\n' | sort)
} | sha256sum | cut -d' ' -f1)
echo "tree digest: $tree"
if [ -n "$expected" ] && [ "$tree" != "$expected" ]; then
    echo "tree digest is not the expected $expected" >&2
    exit 1
fi
epoch=$(git -C "$work/src" log -1 --format=%ct)
git -C "$work/src" ls-files -z --recurse-submodules > "$work/files.list"
tar --null --sort=name --mtime="@$epoch" --owner=0 --group=0 --numeric-owner --transform 's,^,obs-studio/,' \
    -cf "$work/obs.tar" -C "$work/src" -T "$work/files.list" -C "$work/stage" build_dependencies
gzip -n -9 -c "$work/obs.tar" > "$out"
rm -f "$work/obs.tar"
sha256sum "$out"
