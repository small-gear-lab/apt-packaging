#!/bin/bash
# Build ffmpeg 9.1 for Ubuntu 26.04 (resolute): the upstream release archive (pinned by its sha256) with the debian/ of this directory, which is
# the packaging of the ubuntuhandbook1 PPA's ffmpeg 10:9.1-0build6~ubuntu26.04 (unchanged). Suite: resolute.
#
#   build.sh [--no-clean]      -> ~/.cache/ffmpeg-dl/build/*.deb
#
# Version: 10:9.1-0+smallgearlab26.04.1 (the epoch is the PPA's: no ffmpeg of Ubuntu must replace this one, which has more features; see debian/changelog).
# Run it through scripts/build-in-release.sh to build for a release that is not the host's. See scripts/lib/debian-repack.sh and docs/ffmpeg-build.md.
set -euo pipefail
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done
. "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../../scripts/lib/debian-repack.sh"
export DEBREPACK_ORIG_URL=https://ffmpeg.org/releases/ffmpeg-9.1.tar.xz
export DEBREPACK_ORIG_EXT=xz
debrepack ffmpeg 9.1 1a4d394ae63d190a526cd052eb4415c156b5c5e2df37efab41a7de0b8fde2433 "$@"
