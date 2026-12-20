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
# the body is one group: bash reads it to the end before running it, so that this file can be edited while a build runs
{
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
state=${XDG_CACHE_HOME:-$HOME/.cache}/sgl-build/$codename
mkdir -p "$state/home/.local/share/apt"   # the mount point, made here so that it belongs to the user (docker would make it root's)

if [ "$rebuild" = 1 ] || ! docker image inspect "$image" >/dev/null 2>&1; then
    echo "##### building the image $image"
    docker build --pull --build-arg RELEASE="$codename" --build-arg UID="$(id -u)" --build-arg GID="$(id -g)" \
        -t "$image" "$here/build-env"
fi
# The image with the crates installed (scripts/crates-image.sh), when it was made on this very base image: the crates are not installed again in every container.
crates_image=$image-crates
if docker image inspect "$crates_image" >/dev/null 2>&1 \
    && [ "$(docker image inspect "$crates_image" --format '{{index .Config.Labels "sgl.base"}}')" = "$(docker image inspect "$image" --format '{{.Id}}')" ]; then
    image=$crates_image
fi

# our repository of this release as an apt source, if it has been made (an empty one has no InRelease yet)
repo=$here/repos/small-gear-lab/$codename
src=""
# `stable` (what does not depend on a release, docs/README.md) is read next to it, as on the machines
stablerepo=$here/repos/small-gear-lab/stable
if [ -f "$repo/dists/$codename/InRelease" ]; then
    # <codename>-testing only once it has packages (an empty suite has no InRelease, and apt would stop on the missing Release file)
    suites=$codename
    [ -f "$repo/dists/$codename-testing/InRelease" ] && suites="$codename $codename-testing"
    # <codename>-crates (the sources of the Rust crates, sgl-crate-*): the same
    [ -f "$repo/dists/$codename-crates/InRelease" ] && suites="$suites $codename-crates"
    src="printf 'Types: deb\nURIs: file://%s\nSuites: %s\nComponents: main\nSigned-By: %s\n' \
        '$repo' '$suites' '$here/pubkeys/small-gear-lab.asc' \
        | sudo tee /etc/apt/sources.list.d/small-gear-lab.sources >/dev/null;"
fi
if [ -f "$stablerepo/dists/stable/InRelease" ]; then
    src="$src printf '\nTypes: deb\nURIs: file://%s\nSuites: stable\nComponents: main\nSigned-By: %s\n' \
        '$stablerepo' '$here/pubkeys/small-gear-lab.asc' | sudo tee -a /etc/apt/sources.list.d/small-gear-lab.sources >/dev/null;"
fi

# the packages of ours that packaging/<package>/own-build-deps says must be installed first: every binary package of each
# needed source, from the suite <codename> of our repository (Ubuntu's would otherwise satisfy a virtual name such as libcurl-dev)
# A directory of several sources (cosmic) has one debian/<source>/control each; the source is the argument of build.sh that names such a directory.
comp=""
for a in "$@"; do [ -f "$here/packaging/$package/debian/$a/control" ] && comp=$a; done
source=${comp:-$package}
own=""
if [ -f "$repo/dists/$codename/main/binary-amd64/Packages" ] && [ -f "$here/packaging/$package/own-build-deps" ]; then
    needs=$(sed 's/#.*//' "$here/packaging/$package/own-build-deps" | awk -F: -v p="$source" '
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
elif [ -n "$comp" ]; then
    # apt-get build-dep wants a directory with debian/control: a throw-away one with the control file of that source
    deps="sudo apt-get update && ${own:+sudo apt-get install -y $own &&} d=\$(mktemp -d) && mkdir \$d/debian && cp debian/$comp/control \$d/debian/control && (cd \$d && sudo apt-get build-dep -y ./) || exit 1;"
fi

# apt in the container gives up on a stalled connection after 30 s and tries again (a run once waited 4 minutes on one)
src="printf 'Acquire::http::Timeout \"30\";\nAcquire::https::Timeout \"30\";\nAcquire::Retries \"3\";\n' | sudo tee /etc/apt/apt.conf.d/99sgl-build >/dev/null; $src"

# The container builds from a writable copy of this repository (without repos/ and .git: 5 MB), in which the top entry of every
# debian/**/changelog of the package is written for this release: when the distribution there is not the container's codename,
# `~smallgearlab<anything>` becomes `~smallgearlab<VERSION_ID>.1` (or `$SGL_BUILD_NUMBER`: release-plan --force sets the next number of a registered source; or `+smallgearlab...`) and the distribution becomes the
# codename (docs/README.md, "Version rules"). The files of this tree are not touched. For the release a package was written
# for (the same distribution) nothing changes, nor for a changelog whose distribution is `stable`.
prep='w=${XDG_CACHE_HOME:-$HOME/.cache}/sgl-work/'"$package"'; rm -rf $w; mkdir -p $w;
  tar -C "'"$here"'" --exclude=./repos --exclude=./.git -cf - . | tar -C $w -xf -;
  . /etc/os-release;
  find $w/packaging/'"$package"' -path "*debian*" -name changelog | while read -r c; do
    python3 -I - "$c" "$VERSION_CODENAME" "$VERSION_ID" <<"PY" || exit 1
import os, re, sys
p, codename, vid = sys.argv[1:4]
lines = open(p).read().split("\n")
m = re.match(r"^(\S+) \((\S+)\) (\S+); (.*)$", lines[0])
if m and m.group(3) not in (codename, "stable"):   # a changelog written for `stable` is the same for every release
    name, ver, dist, rest = m.groups()
    new = re.sub(r"smallgearlab[0-9.]*$", "smallgearlab" + (os.environ.get("SGL_BUILD_NUMBER") or vid + ".1"), ver) if "smallgearlab" in ver else ver
    lines[0] = f"{name} ({new}) {codename}; {rest}"
    open(p, "w").write("\n".join(lines))
    short = p.split("packaging/")[1]
    print("##### " + short + ": " + ver + " " + dist + " -> " + new + " " + codename)
PY
  done;
  cd $w/packaging/'"$package"';'

# The Rust toolchain: a build.sh that uses scripts/lib/rust.sh wants the package sgl-rust-<major.minor> (RUST_VERSION at the top of this repository; packaging/sgl-rust,
# in `stable`, which is an apt source of the container by now), and, where it runs cargo-cinstall, cargo-c and cmake. No rustup: the toolchain of a build is one version, from a
# package, the same on the host and in every container.
rust=""
if grep -qs 'scripts/lib/rust.sh' "$here/packaging/$package"/*.sh; then
    rv=$(tr -d '[:space:]' < "$here/RUST_VERSION")
    rpk="sgl-rust-${rv%.*}"
    grep -q 'cargo-cinstall' "$here/packaging/$package/build.sh" && rpk="$rpk cargo-c cmake"
    rust="sudo apt-get update -qq && sudo apt-get install -y $rpk || exit 1;"
fi

# A package that needs more in the container than its debian/control says (mozc: Bazel from Google's repository, python3-venv) has a
# packaging/<dir>/container-setup.sh, which runs after the Rust toolchain and before the build dependencies.
setup=""
if [ -f "$here/packaging/$package/container-setup.sh" ]; then
    setup="bash \$HOME/.local/share/apt/packaging/$package/container-setup.sh || exit 1;"
fi

# The sources of the packages of this release (orig: the upstream tarballs, the vendor tarballs) are kept on the host, where the user keeps data, not in
# the home of the container (which is a cache), and are the same directory in the container.
sources=${XDG_DATA_HOME:-$HOME/.local/share}/sgl-packaging/$codename
mkdir -p "$sources"

tty=()
[ -t 0 ] && tty=(-t)
log=$state/log-$package-$(date +%Y%m%d-%H%M%S).txt
echo "##### $package in $image; log: $log"
set +e
docker run --rm "${tty[@]}" --security-opt seccomp=unconfined \
    -u "$(id -u):$(id -g)" -e HOME="$HOME" -e SGL_USE_CRATES=1 ${SGL_BUILD_NUMBER:+-e "SGL_BUILD_NUMBER=$SGL_BUILD_NUMBER"} ${SGL_COSMIC_FLAGS:+-e "SGL_COSMIC_FLAGS=$SGL_COSMIC_FLAGS"} -e USER=builder -e LOGNAME=builder -e TERM="${TERM:-dumb}" \
    -v "$state/home:$HOME" -v "$here:$HOME/.local/share/apt:ro" \
    -v "$sources:$HOME/.local/share/sgl-packaging/$codename" \
    "$image" bash -c "$src $prep $rust $setup $deps exec ./${SGL_BUILD_SCRIPT:-build.sh} \"\$@\"" build.sh "$@" 2>&1 | tee "$log"
# the exit status of the container and of tee, in the log: a run once ended with 2 after a build that had gone through (git, ripgsed), and the log said nothing
rcs=("${PIPESTATUS[@]}")
set -e
echo "##### $package: exit status of the container ${rcs[0]}, of tee ${rcs[1]:-?}" | tee -a "$log"
exit "${rcs[0]}"
}
exit $?
