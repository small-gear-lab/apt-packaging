#!/bin/bash
# Build fcitx5-qt 5.1.17 on Debian's packaging (Debian sid's debian/ with our changes), for Ubuntu 26.04 (resolute).
#
#   build.sh [--no-clean]      -> ~/.cache/fcitx5-qt-dl/build/*.deb
#
# Changes to Debian's: none.
# Ubuntu has an older fcitx5-qt; this one has the version <upstream>-<debian revision>~smallgearlab<release>.<N>, so Ubuntu's
# takes over when it reaches the same upstream release. Run it through scripts/build-in-release.sh to build for a release
# that is not the host's. See scripts/lib/debian-repack.sh and docs/fcitx5-build.md.
set -euo pipefail
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done
. "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../../scripts/lib/debian-repack.sh"
debrepack fcitx5-qt 5.1.17 31a673af5e67aef0fc26ab6a38191d6e1c125366a5a98a3e6809ebe1e98f3b2d "$@"
