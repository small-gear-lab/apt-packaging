#!/bin/bash
# Run packaging/<package>/build.sh inside a container of an Ubuntu release, so that a package can be built for a release
# the host does not run (the next one, or the development series: ubuntu:devel). The debs stay on the host; signing and
# `sgl-reprepro` stay on the host too: the container never sees the signing key.
#
#   scripts/build-in-release.sh [--rebuild-image] <codename> <package> [build.sh arguments...]
#   scripts/build-in-release.sh resolute v4l2loopback build
#
# What the container gets:
#   - $HOME is ~/.cache/sgl-build/<codename>/home on the host (per release, kept between builds: the download caches
#     ~/.cache/<name>-dl and the compiled objects live there). Nothing else of the host's home is visible.
#   - ~/.local/share/apt (this repository) read-only at the same path, and `file:` repository of <codename>
#     (repos/small-gear-lab/<codename>) as an apt source with its public key, so that a package that needs an earlier one
#     of ours (the curl chain) can install it from there.
#   - --security-opt seccomp=unconfined: the default seccomp profile blocks the user namespaces that Bazel (mozc) and
#     other build sandboxes need. The container is disposable (--rm) and runs as the host's uid, not as root.
#   - network; no GitHub token and no `gh`: the scripts read the public API with scripts/lib/gh-public.sh.
# The full output goes to the terminal and, unfiltered, to ~/.cache/sgl-build/<codename>/log-<package>-<time>.txt.
set -euo pipefail
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done
rebuild=0
if [ "${1:-}" = --rebuild-image ]; then rebuild=1; shift; fi
[ $# -ge 2 ] || { echo "usage: $0 [--rebuild-image] <codename> <package> [build.sh arguments...]   (see --help)" >&2; exit 2; }
codename=$1
package=$2
shift 2
here=$(cd "$(dirname "$0")/.." && pwd)
[ -x "$here/packaging/$package/build.sh" ] \
    || { echo "no packaging/$package/build.sh" >&2; exit 1; }
image=sgl-build:$codename
state=$HOME/.cache/sgl-build/$codename
mkdir -p "$state/home/.local/share/apt"   # the mount point, made here so that it belongs to the user (docker would make it root's)

if [ "$rebuild" = 1 ] || ! docker image inspect "$image" >/dev/null 2>&1; then
    echo "##### building the image $image"
    docker build --pull --build-arg RELEASE="$codename" --build-arg UID="$(id -u)" --build-arg GID="$(id -g)" \
        -t "$image" "$here/build-env"
fi

# our repository of this release as an apt source, if it has been made (an empty one has no InRelease yet)
repo=$here/repos/small-gear-lab/$codename
src=""
if [ -f "$repo/dists/$codename/InRelease" ]; then
    src="printf 'Types: deb\nURIs: file://%s\nSuites: %s %s-testing\nComponents: main\nSigned-By: %s\n' \
        '$repo' '$codename' '$codename' '$here/pubkeys/small-gear-lab.asc' \
        | sudo tee /etc/apt/sources.list.d/small-gear-lab.sources >/dev/null && sudo apt-get update -qq;"
fi

tty=()
[ -t 0 ] && tty=(-t)
log=$state/log-$package-$(date +%Y%m%d-%H%M%S).txt
echo "##### $package in $image; log: $log"
docker run --rm "${tty[@]}" --security-opt seccomp=unconfined \
    -u "$(id -u):$(id -g)" -e HOME="$HOME" -e TERM="${TERM:-dumb}" \
    -v "$state/home:$HOME" -v "$here:$HOME/.local/share/apt:ro" \
    -w "$HOME/.local/share/apt/packaging/$package" \
    "$image" bash -c "$src exec ./build.sh \"\$@\"" build.sh "$@" 2>&1 | tee "$log"
