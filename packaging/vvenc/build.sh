#!/bin/bash
# Build vvenc 1.13.1 for Ubuntu 26.04 (resolute): the upstream release archive (pinned by its sha256) with the debian/ of this directory, which is
# the packaging of the ubuntuhandbook1 PPA's vvenc 1.13.1-0build1~ubuntu2604 (unchanged). Suite: resolute.
#
#   build.sh [--no-clean]      -> ~/.cache/vvenc-dl/build/*.deb
#
# Version: 1.13.1-1~smallgearlab26.04.1 (the revision is 1, not 0: a library depends on `>= <upstream version>`, which a `-0~` version would not satisfy).
# Run it through scripts/build-in-release.sh to build for a release that is not the host's. See scripts/lib/debian-repack.sh and docs/ffmpeg-build.md.
set -euo pipefail
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done
. "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../../scripts/lib/debian-repack.sh"
export DEBREPACK_ORIG_URL=https://github.com/fraunhoferhhi/vvenc/archive/refs/tags/v1.13.1.tar.gz
export DEBREPACK_ORIG_EXT=gz
debrepack vvenc 1.13.1 9d0d88319b9c200ebf428471a3f042ea7dcd868e8be096c66e19120a671a0bc8 "$@"
