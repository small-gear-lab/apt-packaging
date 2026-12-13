#!/bin/bash
# Make, or bring up to date, the image of the crates of a release: sgl-build:<codename>-crates is sgl-build:<codename> (or the image of the crates that
# there was) with the packages sgl-crate-* of the suite <codename>-crates installed, the dpkg record included. A build container that starts from it has
# the crates already (apt does not install them again), and is as clean as the base image otherwise: the crates are the source of the application and not
# one of its build dependencies. Only what the suite has and the image has not is installed: the next run starts from the image of the crates that there is, so that a new
# crate costs a new layer of its own size. It starts from the base again (and installs every crate) when the base image is another one than the one it was made on (the label
# sgl.base), and when the image has 100 layers (docker allows 127): that is also the way to make one layer of them.
#
#   scripts/crates-image.sh [--rebuild] <codename>
#     --rebuild  start from the base image and install every crate in one layer, whatever the image of the crates is (it is made again: the layers
#                that every update added become one; the old image stays as an image without a name until `docker image prune`)
#
# scripts/build-in-release.sh starts the build containers from this image when it exists. Not signed or exported here: the suite is made by `build.sh crates`.
set -euo pipefail
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done
rebuild=0
if [ "${1:-}" = --rebuild ]; then rebuild=1; shift; fi
[ $# -eq 1 ] || { echo "usage: $0 [--rebuild] <codename>   (see --help)" >&2; exit 2; }
codename=$1
here=$(cd "$(dirname "$0")/.." && pwd)
repo=$here/repos/small-gear-lab/$codename
base=sgl-build:$codename
image=$base-crates
[ -f "$repo/dists/$codename-crates/InRelease" ] || { echo "no suite $codename-crates yet (build.sh crates makes it)" >&2; exit 1; }
docker image inspect "$base" >/dev/null 2>&1 || { echo "no image $base: run scripts/build-in-release.sh <codename> <package> once" >&2; exit 1; }
base_id=$(docker image inspect "$base" --format '{{.Id}}')
from=$base
if [ "$rebuild" = 1 ]; then
    echo "--rebuild: starting from $base"
elif docker image inspect "$image" >/dev/null 2>&1; then
    made_on=$(docker image inspect "$image" --format '{{index .Config.Labels "sgl.base"}}')
    layers=$(docker image inspect "$image" --format '{{len .RootFS.Layers}}')
    if [ "$made_on" != "$base_id" ]; then
        echo "$image was made on another base image: starting from $base"
    elif [ "$layers" -ge 100 ]; then
        echo "$image has $layers layers: starting from $base"
    else
        from=$image
    fi
fi
name=sgl-crates-image-$$
trap 'docker rm -f "$name" >/dev/null 2>&1 || true' EXIT
# in the container: the suite as a source, the crates that it has and the image has not, installed. The path of the repository is the one that the host has (a file: source).
docker run --name "$name" --security-opt seccomp=unconfined -u "$(id -u):$(id -g)" -e HOME="$HOME" \
    -v "$here:$HOME/.local/share/apt:ro" "$from" bash -c '
set -euo pipefail
repo='"'$HOME/.local/share/apt/repos/small-gear-lab/$codename'"'
printf "Types: deb\nURIs: file://%s\nSuites: %s-crates\nComponents: main\nSigned-By: %s\n" "$repo" '"'$codename'"' '"'$HOME/.local/share/apt/pubkeys/small-gear-lab.asc'"' \
    | sudo tee /etc/apt/sources.list.d/small-gear-lab-crates.sources >/dev/null
sudo apt-get update -qq
want=$(apt-cache search --names-only "^sgl-crate-" | cut -d" " -f1 | sort)
have=$(dpkg-query -W -f="\${Package}\n" "sgl-crate-*" 2>/dev/null | sort || true)
new=$(comm -23 <(echo "$want") <(echo "$have"))
echo "crates in the suite: $(echo "$want" | wc -l), in the image: $(echo "$have" | rg -c . || echo 0), to install: $(echo "$new" | rg -c . || echo 0)"
if [ -n "$new" ]; then sudo apt-get install -y --no-install-recommends $new >/dev/null; fi
sudo rm -f /etc/apt/sources.list.d/small-gear-lab-crates.sources
sudo rm -rf /var/lib/apt/lists/*
'
docker commit --change "LABEL sgl.base=$base_id" "$name" "$image" >/dev/null
echo "$image: $(docker image inspect "$image" --format '{{.Size}}' | awk '{printf "%.1f GB", $1/1e9}')"
