#!/bin/bash
# Build the evdi package of Synaptics (DisplayLink) with the patches in patches/. Suite: stable (the deb is the same for
# every release: the module is built by DKMS where it is installed). Register it with:
#   SGL_REPREPRO_RELEASE=stable sgl-reprepro includedeb stable <deb>
#
#   build.sh build [--no-clean]   download evdi <synaptics-version> (default below) with apt, check that the version is
#                                 the one asked for, apply the patches in patches/ to the DKMS source in the package
#                                 (usr/src/evdi-<upstream>/), change the version to <synaptics-version>+smallgearlab<N>
#                                 (N: REVISION in the environment, default 2) and pack it again with dpkg-deb. The deb
#                                 ends up in ~/.cache/evdi-dl/out/. Nothing is compiled here: the package builds the
#                                 module with DKMS when it is installed, for every kernel that has headers.
#                                 --no-clean is accepted and does nothing (there is nothing to keep).
#
# Installing the package does not load the new module: the one that runs stays until evdi is unloaded or the machine is
# restarted (unloading it takes the DisplayLink outputs away).
#
# The source of the module is GPL-2.0 and stays in the package, with the patches applied.
set -euo pipefail
# -h/--help: the comment at the top of this file, before anything else is read or done.
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done

here=$(cd "$(dirname "$0")" && pwd)
cmd=${1:-}
[ "$cmd" = build ] || { echo "usage: $0 build [--no-clean]   (see --help)" >&2; exit 2; }
syn_version=${SYNAPTICS_VERSION:-1.15.1-197}
upstream=${syn_version%-*}
revision=${REVISION:-2}
new_version="${syn_version}+smallgearlab${revision}"

root=${XDG_CACHE_HOME:-$HOME/.cache}/evdi-dl
rm -rf "$root/work" "$root/out"
mkdir -p "$root/dl" "$root/work" "$root/out"

echo "##### fetching evdi=$syn_version"
if ! (cd "$root/dl" && apt-get download "evdi=$syn_version" 2>/dev/null); then
    # no Synaptics repository in apt here (a build container has none, and not its key): the file of the package, pinned by its sha256
    # (www.synaptics.com/.../Ubuntu/pool/stable/main/amd64/, as `apt-get download --print-uris` names it)
    pinned_version=1.15.1-197
    pinned_sha256=0201848d1ad7283d28ca1ba9b81edf8581c07b89c5ad5302b773e615b1d0489a
    [ "$syn_version" = "$pinned_version" ] || { echo "evdi $syn_version is not in apt here, and only $pinned_version is pinned for a download" >&2; exit 1; }
    . "$here/../../scripts/lib/download.sh"
    sgl_download "https://www.synaptics.com/sites/default/files/Ubuntu/pool/stable/main/amd64/evdi-${syn_version}_amd64.deb" "$root/dl/evdi_${syn_version}_amd64.deb"
    echo "$pinned_sha256  $root/dl/evdi_${syn_version}_amd64.deb" | sha256sum -c - || exit 1
fi
deb=$(ls "$root/dl"/evdi_"$syn_version"_amd64.deb)

echo "##### unpacking"
dpkg-deb -R "$deb" "$root/work/pkg"
src="$root/work/pkg/usr/src/evdi-$upstream"
[ -d "$src" ] || { echo "no DKMS source at usr/src/evdi-$upstream in the package" >&2; exit 1; }

echo "##### applying the patches"
for p in "$here"/patches/*.patch; do
    echo "  $(basename "$p")"
    patch -d "$src" -p1 --no-backup-if-mismatch < "$p"
done

echo "##### version $syn_version -> $new_version"
sed -i "s/^Version: .*/Version: $new_version/" "$root/work/pkg/DEBIAN/control"

echo "##### packing"
dpkg-deb --root-owner-group -Zxz -b "$root/work/pkg" "$root/out/evdi_${new_version}_amd64.deb"
dpkg-deb -f "$root/out/evdi_${new_version}_amd64.deb" Package Version Depends
echo "done: $root/out"
