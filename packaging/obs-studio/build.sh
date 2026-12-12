#!/bin/bash
# Build obs-studio 33.0.2 for Ubuntu 26.04 (resolute): the orig tarball of the OBS project's PPA (pinned by sha256) with the debian/ of this
# directory, which is the packaging of that PPA's obs-studio 33.0.2-0obsproject1~resolute without the OAuth keys (see debian/rules).
#
#   build.sh [--no-clean]      -> ~/.cache/obs-studio-dl/build/*.deb
#
# The orig tarball (184 MB) is the upstream tag 33.0.2 with its submodules (compared by content: no difference), plus build_dependencies/:
# the CEF 7871 binary distribution of OBS (cdn-fastly.obsproject.com/downloads/cef_binary_7871_linux_x86_64_v2.tar.xz with
# `strip --strip-unneeded` applied to libcef.so: the rest is identical) and the AJA SDK. The CEF binary is the one prebuilt binary in this
# package: Chromium is not built here. See docs/obs-studio-build.md.
# Run it through scripts/build-in-release.sh to build for a release that is not the host's. See scripts/lib/debian-repack.sh.
set -euo pipefail
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done
. "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../../scripts/lib/debian-repack.sh"
export DEBREPACK_ORIG_URL=https://ppa.launchpadcontent.net/obsproject/obs-studio/ubuntu/pool/main/o/obs-studio/obs-studio_33.0.2.orig.tar.gz
export DEBREPACK_ORIG_EXT=gz
debrepack obs-studio 33.0.2 45de0a4d5742066ecc3101888c1b10f9da92aac49758c82ba455458adf7159cf "$@"
