#!/bin/bash
# Build fcitx5 5.1.25 on Debian's packaging (Debian sid's debian/ with our changes), for Ubuntu 26.04 (resolute).
#
#   build.sh [--no-clean]      -> ~/.cache/fcitx5-dl/build/*.deb
#
# Changes to Debian's: fcitx5-frontend-all does not depend on the GTK2 frontend.
# Ubuntu has an older fcitx5; this one has the version <upstream>-<debian revision>~smallgearlab<release>.<N>, so Ubuntu's
# takes over when it reaches the same upstream release. Run it through scripts/build-in-release.sh to build for a release
# that is not the host's. See scripts/lib/debian-repack.sh and docs/fcitx5-build.md.
set -euo pipefail
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done
. "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../../scripts/lib/debian-repack.sh"
debrepack fcitx5 5.1.25 2f9d995d750f9a1b5478a17664acb4b9f1d2c4556fd654a536fac9caa32e47ed "$@"
