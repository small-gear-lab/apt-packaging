#!/bin/bash
# Build fcitx5-configtool 5.1.18 on Debian's packaging (Debian sid's debian/ with our changes), for Ubuntu 26.04 (resolute).
#
#   build.sh [--no-clean]      -> ~/.cache/fcitx5-configtool-dl/build/*.deb
#
# Changes to Debian's: no KDE (no kde-config-fcitx5, no KDBusAddons / KWindowSystem).
# Ubuntu has an older fcitx5-configtool; this one has the version <upstream>-<debian revision>~smallgearlab<release>.<N>, so Ubuntu's
# takes over when it reaches the same upstream release. Run it through scripts/build-in-release.sh to build for a release
# that is not the host's. See scripts/lib/debian-repack.sh and docs/fcitx5-build.md.
set -euo pipefail
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done
. "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../../scripts/lib/debian-repack.sh"
debrepack fcitx5-configtool 5.1.18 767ce1a2e5bf922875d547dd5297061746981ee34db6f76fd90ae5fab029a7b6 "$@"
