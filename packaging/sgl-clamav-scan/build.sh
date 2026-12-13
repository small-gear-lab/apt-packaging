#!/bin/bash
# Build sgl-clamav-scan: the ClamAV scan scripts and systemd timers of this machine. Suite: stable (Architecture: all; shell scripts).
#
# Usage: build.sh [--no-clean]     (--no-clean is accepted and does nothing)
#
# What is in it: /usr/bin/clamav-weekly-scan (Saturday 03:00: /home and /tmp), clamav-monthly-deps-scan (Monday to Friday 12:30: only the
# files of the dependency caches that changed since the last run; a full pass every 85 days), clamav-full-scan (by hand: clamscan over
# /), clamav-notify-chatwork (the report, through `cw`); the helpers in /usr/lib/sgl-clamav-scan; the shipped exclude lists in
# /usr/share/sgl-clamav-scan; two timers and their services in /usr/lib/systemd/system (switched on at the first install).
# Per-machine settings are not in the package: /etc/sgl-clamav-scan/scan.conf and the exclude-{dir,file}.d/*.re drop-ins (see lib/config.sh).
# The version is the one of the first entry of debian/changelog. The deb ends up in ~/.cache/sgl-clamav-scan-dl/out/.
set -euo pipefail
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done
here=$(cd "$(dirname "$0")" && pwd)
version=$(sed -n '1s/^sgl-clamav-scan (\(.*\)) .*/\1/p' "$here/debian/changelog")
[ -n "$version" ] || { echo "no version in debian/changelog" >&2; exit 1; }
root=${XDG_CACHE_HOME:-$HOME/.cache}/sgl-clamav-scan-dl
rm -rf "$root/work" "$root/out"
pkg=$root/work/pkg
doc=$pkg/usr/share/doc/sgl-clamav-scan
mkdir -p "$pkg/DEBIAN" "$pkg/usr/bin" "$pkg/usr/lib/sgl-clamav-scan" "$pkg/usr/share/sgl-clamav-scan" \
    "$pkg/usr/lib/systemd/system" "$pkg/etc/sgl-clamav-scan/exclude-dir.d" "$pkg/etc/sgl-clamav-scan/exclude-file.d" "$doc" "$root/out"
for f in "$here"/files/bin/*; do sh -n "$f"; install -m 0755 "$f" "$pkg/usr/bin/"; done
for f in "$here"/files/lib/*; do sh -n "$f"; install -m 0644 "$f" "$pkg/usr/lib/sgl-clamav-scan/"; done
install -m 0644 "$here"/files/share/*.re "$pkg/usr/share/sgl-clamav-scan/"
install -m 0644 "$here"/files/units/* "$pkg/usr/lib/systemd/system/"
for s in postinst prerm postrm; do install -m 0755 "$here/debian/$s" "$pkg/DEBIAN/$s"; done
cat > "$pkg/DEBIAN/control" <<CONTROL
Package: sgl-clamav-scan
Version: $version
Architecture: all
Maintainer: small-gear-lab <289302950+marie-222@users.noreply.github.com>
Section: utils
Priority: optional
Depends: clamav, clamav-daemon, clamav-freshclam, coreutils, findutils, util-linux, libc-bin, systemd, mawk | gawk
Recommends: chatwork-cli
Description: scheduled ClamAV scans of /home with a report to Chatwork
 A weekly scan of /home and /tmp and a daily scan of what changed in the
 dependency caches (npm, cargo, gradle, ...) of the user with uid 1000, both
 run through clamd with several clamdscan jobs in parallel (files over 25 MB
 go to clamscan). A finished scan is reported with the Chatwork CLI (cw send
 clamav-report); without cw it is only logged. clamav-full-scan scans / once,
 by hand. What is not scanned: the list in /usr/share/sgl-clamav-scan plus
 the *.re files in /etc/sgl-clamav-scan/exclude-{dir,file}.d/.
CONTROL
gzip -9n -c "$here/debian/changelog" > "$doc/changelog.gz"
cat > "$doc/copyright" <<'COPY'
Copyright (c) 2026 Small Gear Lab
Copyright (c) 2026 Marie

Licensed under either of the Apache License, Version 2.0 (/usr/share/common-licenses/Apache-2.0) or the MIT license, at your option.
COPY
find "$pkg" -type d -exec chmod 0755 {} +
find "$pkg/usr/share/doc" -type f -exec chmod 0644 {} +
deb=$root/out/sgl-clamav-scan_${version}_all.deb
dpkg-deb --root-owner-group -Zxz -b "$pkg" "$deb"
dpkg-deb -f "$deb" Package Version Architecture Depends
echo "done: $deb"
