#!/bin/bash
# Build obs-studio 33.0.3 for Ubuntu 26.04 (resolute): an orig tarball assembled here (assemble-orig.sh) with the debian/ of this directory, which is
# the packaging of the OBS project's PPA (its obs-studio 33.0.2-0obsproject1~resolute, the last one published) without the OAuth keys (see debian/rules).
#
#   build.sh [--no-clean]      -> ~/.cache/obs-studio-dl/build/*.deb
#
# The orig tarball (183 MB) is the upstream tag 33.0.3 with its submodules, plus build_dependencies/: the CEF 7871 binary distribution of OBS
# (cdn-fastly.obsproject.com, sha256 read from the flatpak manifest of the tag, with `strip --strip-unneeded` applied to libcef.so) and the AJA SDK
# (as in the orig of 33.0.2). The CEF binary is the one prebuilt binary in this package: Chromium is not built here. The tarball is made
# by assemble-orig.sh, which checks its content against the tree digest pinned below (the bytes of the tarball differ between machines). See docs/obs-studio-build.md.
# Run it through scripts/build-in-release.sh to build for a release that is not the host's. See scripts/lib/debian-repack.sh.
set -euo pipefail
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done
. "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../../scripts/lib/debian-repack.sh"
export DEBREPACK_ORIG_EXT=gz
version=33.0.3
orig=${XDG_CACHE_HOME:-$HOME/.cache}/obs-studio-dl/dl/obs-studio_$version.orig.tar.gz
mkdir -p "$(dirname "$orig")"
tree=dcbacdf62df4aa84067b4d3f14f8918839ac360b3bf4f9ad3f9c1f0419ee9f51
[ -f "$orig" ] || "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/assemble-orig.sh" "$version" "$orig" "$tree"
# the tarball was checked by content when it was made (assemble-orig.sh); debrepack gets its own sha256
debrepack obs-studio "$version" "$(sha256sum "$orig" | cut -d' ' -f1)" "$@"
