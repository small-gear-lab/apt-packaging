#!/bin/bash
# Build sureal 0.9.0 for Ubuntu 26.04 (resolute): the upstream release archive (pinned by its sha256) with the debian/ of this directory, which is
# the packaging of the ubuntuhandbook1 PPA's sureal 0.9.0-1build1~ubuntu2604 (unchanged). Suite: resolute.
#
#   build.sh [--no-clean]      -> ~/.cache/sureal-dl/build/*.deb
#
# Version: 0.9.0-1~smallgearlab26.04.1 (the revision is 1, not 0: a library depends on `>= <upstream version>`, which a `-0~` version would not satisfy).
# Run it through scripts/build-in-release.sh to build for a release that is not the host's. See scripts/lib/debian-repack.sh and docs/ffmpeg-build.md.
set -euo pipefail
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done
. "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../../scripts/lib/debian-repack.sh"
export DEBREPACK_ORIG_URL=https://github.com/Netflix/sureal/archive/refs/tags/v0.9.0.tar.gz
export DEBREPACK_ORIG_EXT=gz
debrepack sureal 0.9.0 874112de8b158150170c4b22458d6da4f597c7153bea295880cad83a4f5a3535 "$@"
