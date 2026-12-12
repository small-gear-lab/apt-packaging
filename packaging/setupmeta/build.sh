#!/bin/bash
# Build setupmeta 3.8.0 for Ubuntu 26.04 (resolute): the upstream release archive (pinned by its sha256) with the debian/ of this directory, which is
# the packaging of the ubuntuhandbook1 PPA's setupmeta 3.8.0-0build1~ubuntu2604 (unchanged). Suite: resolute.
#
#   build.sh [--no-clean]      -> ~/.cache/setupmeta-dl/build/*.deb
#
# Version: 3.8.0-1~smallgearlab26.04.1 (the revision is 1, not 0: a library depends on `>= <upstream version>`, which a `-0~` version would not satisfy).
# Run it through scripts/build-in-release.sh to build for a release that is not the host's. See scripts/lib/debian-repack.sh and docs/ffmpeg-build.md.
set -euo pipefail
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done
. "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../../scripts/lib/debian-repack.sh"
export DEBREPACK_ORIG_URL=https://github.com/codrsquad/setupmeta/archive/refs/tags/v3.8.0.tar.gz
export DEBREPACK_ORIG_EXT=gz
debrepack setupmeta 3.8.0 17a679356af2184b03c2b062f3bb56c11af0177ec3b8d2d63af4e432ded9e37b "$@"
