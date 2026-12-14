#!/bin/bash
# Take the .deb of Cloudflare WARP as it is, from the apt repository of Cloudflare (pkg.cloudflareclient.com). Suite: stable.
#
# Usage: build.sh [--no-clean] [version]
#        build.sh                       ->  the newest version in the repository
#        build.sh 2026.9.3927.0         ->  that version, if the repository still lists it
#
# The chain is checked the way apt checks it: InRelease is verified with the key of Cloudflare (the Signed-By of the source,
# /usr/share/keyrings/cloudflare-warp-archive-keyring.gpg; KEYRING in the environment names another file), the sha256 of
# main/binary-amd64/Packages is read from the verified InRelease and compared with the file, and the sha256 of the deb is read from
# that Packages file and compared with the downloaded deb. The deb is not changed. It ends up in ~/.cache/cloudflare-warp-dl/out/.
# Register it with: SGL_REPREPRO_RELEASE=stable sgl-reprepro includedeb stable <deb>
#
# Cloudflare has one pool per release (pool/resolute/..., pool/noble/...), and only the releases it has made a suite for: there is
# no `stonking` yet. The deb is the same for the releases that matter here, so the suite named by SUITE (default: resolute) is the one
# that is read; the recipe does not change when Cloudflare adds a suite for a new release.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
. "$here/../../scripts/lib/vendor-deb.sh"
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done
args=(); for a in "$@"; do [ "$a" = --no-clean ] || args+=("$a"); done
set -- ${args[@]+"${args[@]}"}
base=https://pkg.cloudflareclient.com
suite=${SUITE:-resolute}
keyring=${KEYRING:-/usr/share/keyrings/cloudflare-warp-archive-keyring.gpg}
[ -r "$keyring" ] || { echo "no keyring $keyring (the key of the repository of Cloudflare)" >&2; exit 1; }
command -v gpgv >/dev/null || { echo "gpgv is needed to check InRelease" >&2; exit 1; }
root=${XDG_CACHE_HOME:-$HOME/.cache}/cloudflare-warp-dl
rm -rf "$root/dl"
mkdir -p "$root/dl" "$root/out"
dl=$root/dl

echo "== InRelease of $suite"
vendor_download "$base/dists/$suite/InRelease" "$dl/InRelease"
gpgv --keyring "$keyring" --output "$dl/Release" "$dl/InRelease" 2>&1 | sed 's/^/   /'
[ -s "$dl/Release" ] || { echo "InRelease is not signed by the key of Cloudflare" >&2; exit 1; }
rel_suite=$(sed -n 's/^Suite: //p' "$dl/Release")
[ "$rel_suite" = "$suite" ] || { echo "InRelease is for suite '$rel_suite', not '$suite'" >&2; exit 1; }

echo "== Packages (amd64, main)"
index=main/binary-amd64/Packages
want=$(awk -v f="$index" '/^SHA256:/ {s=1; next} /^[A-Za-z]/ {s=0} s && $3 == f {print $1}' "$dl/Release")
[ -n "$want" ] || { echo "$index is not in the SHA256 list of InRelease" >&2; exit 1; }
vendor_download "$base/dists/$suite/$index" "$dl/Packages"
got=$(sha256sum "$dl/Packages" | cut -d' ' -f1)
[ "$got" = "$want" ] || { echo "sha256 of $index is $got, InRelease says $want" >&2; exit 1; }
echo "   sha256 of $index matches InRelease: $got"

# one line per version of cloudflare-warp: version filename sha256 size
awk 'BEGIN { RS = ""; FS = "\n" }
     { p = v = f = s = z = ""
       for (i = 1; i <= NF; i++) {
           if ($i ~ /^Package: /) p = substr($i, 10)
           else if ($i ~ /^Version: /) v = substr($i, 10)
           else if ($i ~ /^Filename: /) f = substr($i, 11)
           else if ($i ~ /^SHA256: /) s = substr($i, 9)
           else if ($i ~ /^Size: /) z = substr($i, 7)
       }
       if (p == "cloudflare-warp") print v, f, s, z }' "$dl/Packages" > "$dl/versions.txt"
[ -s "$dl/versions.txt" ] || { echo "cloudflare-warp is not in $index" >&2; exit 1; }
if [ -n "${1:-}" ]; then
    line=$(awk -v v="$1" '$1 == v' "$dl/versions.txt")
    [ -n "$line" ] || { echo "version $1 is not in the repository; it has: $(cut -d' ' -f1 "$dl/versions.txt" | paste -sd' ')" >&2; exit 1; }
else
    line=$(sort -V "$dl/versions.txt" | tail -n 1)
fi
read -r version filename sha size <<<"$line"

file=cloudflare-warp_${version}_amd64.deb
echo "== $filename ($size bytes)"
vendor_download "$base/$filename" "$dl/$file"
[ "$(stat -c %s "$dl/$file")" = "$size" ] || { echo "size of the deb is not $size" >&2; exit 1; }
vendor_verify "$dl/$file" cloudflare-warp "$version" "$here/SHA256SUMS" "$sha"
cp -f "$dl/$file" "$root/out/$file"
dpkg-deb -f "$root/out/$file" Package Version Depends | cut -c1-160
echo "done: $root/out/$file"
