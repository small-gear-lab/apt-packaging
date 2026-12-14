#!/bin/bash
# Make the repository of another Ubuntu release next to the existing ones: repos/small-gear-lab/<codename>/conf/distributions, made from
# the one of an existing release (same key, same layout), with its own db/, dists/ and pool/ when the first deb is
# included. Nothing is signed or exported here.
#
#   scripts/new-release.sh <codename> <ubuntu-version> [<from-codename>]
#   scripts/new-release.sh <codename> 28.04             # copies repos/small-gear-lab/resolute (the default for <from-codename>)
#
# Then:
#   SGL_REPREPRO_RELEASE=<codename> sgl-reprepro includedeb <codename> <debs>     (or run it on that release)
#   nothing for the machines: sgl-apt-serve serves the new repository at once (/dists/<codename>), and the upgrader moves the suites of
#   the source; for a new machine, Suites: <codename> <codename>-testing in system/apt/small-gear-lab.sources.in
# See docs/README.md, "Several Ubuntu releases".
set -euo pipefail
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done
[ $# -ge 2 ] && [ $# -le 3 ] || { echo "usage: $0 <codename> <ubuntu-version> [<from-codename>]   (see --help)" >&2; exit 2; }
codename=$1
version=$2
from=${3:-resolute}
here=$(cd "$(dirname "$0")/.." && pwd)
name=${REPONAME:-small-gear-lab}
src=$here/repos/$name/$from/conf/distributions
dst=$here/repos/$name/$codename
case "$codename" in *[!a-z0-9-]*|'') echo "bad codename: $codename" >&2; exit 2 ;; esac
case "$version" in [0-9][0-9].[0-9][0-9]) ;; *) echo "version must look like 26.04: $version" >&2; exit 2 ;; esac
[ -f "$src" ] || { echo "no $src" >&2; exit 1; }
[ ! -e "$dst" ] || { echo "$dst exists" >&2; exit 1; }

mkdir -p "$dst/conf"
# the codenames, and the "Ubuntu <x> (<codename>)" of the descriptions; the key and the layout stay
sed -e "s/Codename: $from\(-testing\|-crates\)\?\$/Codename: $codename\1/" \
    -e "s/for Ubuntu [0-9][0-9]\.[0-9][0-9] ($from)/for Ubuntu $version ($codename)/" "$src" > "$dst/conf/distributions"
echo "made $dst/conf/distributions:"
sed -n '/^Codename:\|^Description:/p' "$dst/conf/distributions"
