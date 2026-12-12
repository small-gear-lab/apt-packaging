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
#   - build dependencies: `apt-get build-dep` of packaging/<package>/debian/control, if that file exists (the repository of
#     <codename> is an apt source by then, so our own packages are found).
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
        | sudo tee /etc/apt/sources.list.d/small-gear-lab.sources >/dev/null;"
fi

# the packages of ours that packaging/<package>/own-build-deps says must be installed first: every binary package of each
# needed source, from the suite <codename> of our repository (Ubuntu's would otherwise satisfy a virtual name such as libcurl-dev)
own=""
if [ -f "$repo/dists/$codename/main/binary-amd64/Packages" ] && [ -f "$here/packaging/$package/own-build-deps" ]; then
    needs=$(sed 's/#.*//' "$here/packaging/$package/own-build-deps" | awk -F: -v p="$package" '
        { n = split($1, s, " "); for (i = 1; i <= n; i++) if (s[i] == p) { m = split($2, d, " "); for (j = 1; j <= m; j++) if (d[j] != "none") print d[j] } }')
    if [ -n "$needs" ]; then
        # "<source>/<binary>" names one binary package (a source with flavours that conflict, such as curl); a bare
        # "<source>" means every binary package of that source in the suite <codename> of our repository
        named=$(printf '%s\n' "$needs" | awk -F/ 'NF == 2 { print $2 }' | tr '\n' ' ')
        whole=$(printf '%s\n' "$needs" | awk -F/ 'NF == 1')
        own=$named
        if [ -n "$whole" ]; then
            own="$own$(awk -v needs="$whole" 'BEGIN { n = split(needs, a, "\n"); for (i = 1; i <= n; i++) want[a[i]] = 1 }
                /^Package: / { pkg = $2; src = pkg } /^Source: / { src = $2 }
                /^$/ { if (pkg != "" && (src in want)) print pkg; pkg = ""; src = "" }
                END { if (pkg != "" && (src in want)) print pkg }' "$repo/dists/$codename/main/binary-amd64/Packages" | tr '\n' ' ')"
        fi
        echo "##### own build dependencies from $codename: ${needs//$'\n'/ } -> $own"
    fi
fi

# build dependencies of a package that has one debian/control of its own (the sources of our repository are in place by now)
deps=""
if [ -f "$here/packaging/$package/debian/control" ]; then
    deps="sudo apt-get update && ${own:+sudo apt-get install -y $own &&} sudo apt-get build-dep -y ./ || exit 1;"
fi

# apt in the container gives up on a stalled connection after 30 s and tries again (a run once waited 4 minutes on one)
src="printf 'Acquire::http::Timeout \"30\";\nAcquire::https::Timeout \"30\";\nAcquire::Retries \"3\";\n' | sudo tee /etc/apt/apt.conf.d/99sgl-build >/dev/null; $src"

tty=()
[ -t 0 ] && tty=(-t)
log=$state/log-$package-$(date +%Y%m%d-%H%M%S).txt
echo "##### $package in $image; log: $log"
docker run --rm "${tty[@]}" --security-opt seccomp=unconfined \
    -u "$(id -u):$(id -g)" -e HOME="$HOME" -e USER=builder -e LOGNAME=builder -e TERM="${TERM:-dumb}" \
    -v "$state/home:$HOME" -v "$here:$HOME/.local/share/apt:ro" \
    -w "$HOME/.local/share/apt/packaging/$package" \
    "$image" bash -c "$src $deps exec ./build.sh \"\$@\"" build.sh "$@" 2>&1 | tee "$log"
