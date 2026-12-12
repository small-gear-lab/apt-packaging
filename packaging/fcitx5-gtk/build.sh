#!/bin/bash
# Build fcitx5-gtk 5.1.8 on Debian's packaging (Debian sid's debian/ with our changes), for Ubuntu 26.04 (resolute).
#
#   build.sh [--no-clean]      -> ~/.cache/fcitx5-gtk-dl/build/*.deb
#
# Changes to Debian's: no GTK2 IM module (fcitx5-frontend-gtk2).
# Ubuntu has an older fcitx5-gtk; this one has the version <upstream>-<debian revision>~smallgearlab<release>.<N>, so Ubuntu's
# takes over when it reaches the same upstream release. Run it through scripts/build-in-release.sh to build for a release
# that is not the host's. See scripts/lib/debian-repack.sh and docs/fcitx5-build.md.
set -euo pipefail
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done
. "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../../scripts/lib/debian-repack.sh"
debrepack fcitx5-gtk 5.1.8 204ccf480d6d43a2e31d20d01fc6dfd4a93fb673789b3e054433e236e83c3065 "$@"
