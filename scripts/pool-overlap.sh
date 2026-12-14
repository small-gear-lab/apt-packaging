#!/bin/bash
# Paths that two packages of a release ship (the registered versions of <codename>: the Packages index of the suite), one line per path with the packages.
# A package that was built in a tree that held the files of another one (a shared target directory, a staging directory) has them in its deb: dpkg then refuses
# to unpack the second of the two. The pairs that exclude each other by Conflicts (curl-openssl / curl-rustls and their libraries) are expected.
#   scripts/pool-overlap.sh [codename ...]        (default: every release that has a repository here)
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
releases=("$@")
if [ ${#releases[@]} -eq 0 ]; then
    for d in "$here"/repos/small-gear-lab/*/; do
        r=$(basename "$d")
        [ "$r" = stable ] || releases+=("$r")
    done
fi
for r in "${releases[@]}"; do
    repo=$here/repos/small-gear-lab/$r
    echo "######## $r"
    tmp=$(mktemp)
    sed -n 's/^Filename: //p' "$repo/dists/$r/main/binary-amd64/Packages" | while read -r f; do
        p=$(basename "$f" | cut -d_ -f1)
        dpkg-deb -c "$repo/$f" | awk -v p="$p" '$1 !~ /^d/ {print $6 "\t" p}' | sed 's|^\./||'
    done > "$tmp"
    echo "files: $(wc -l < "$tmp")"
    awk -F'\t' '{n[$1]++; o[$1]=o[$1]" "$2} END{for(f in n) if(n[f]>1) print f"\t"o[f]}' "$tmp" | sort
    rm -f "$tmp"
done
