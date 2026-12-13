#!/bin/bash
# Build the storytold-effectcraft debs (the EffectCraft image editor and effectcraft-cli, with its MCP server) from the upstream
# release tag, with the Rust toolchain of RUST_VERSION (package sgl-rust-<major.minor>, not rustup, not Ubuntu's rustc/cargo).
#
#   build.sh fetch [version]   download the tag tarball, check it, then `cargo fetch --locked` every crate into a
#                              CARGO_HOME that is snapshotted (needs the network; the only step that does).
#                              Not `cargo vendor`: the lock names one craft-libs crate from several git revisions.
#   build.sh build [version] [--no-clean]
#                              fresh unpack (or, with --no-clean, the work tree of the last build), check that the
#                              local rustc is new enough, build offline
#
# debian/ in this directory is the source of truth; the work tree is thrown away on every build.
# Layout: ~/.cache/effectcraft-dl/{orig,deb/build,log}. The deb ends up in deb/build/. Add it with
#   sgl-reprepro includedeb resolute-testing ~/.cache/effectcraft-dl/deb/build/storytold-effectcraft*_<version>-*.deb
set -euo pipefail
# -h/--help: the comment at the top of this file, before anything else is read or done.
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done

here=$(cd "$(dirname "$0")" && pwd)
# --no-clean (build only): keep the work tree of the last build (the unpacked source and target/), so that cargo
# only compiles what changed. Without it every build starts from a fresh tree.
noclean=0
args=()
for a in "$@"; do
    if [ "$a" = --no-clean ]; then noclean=1; else args+=("$a"); fi
done
set -- ${args[@]+"${args[@]}"}
cmd=${1:-}
version=${2:-0.25.1}
dl=${XDG_CACHE_HOME:-$HOME/.cache}/effectcraft-dl
origdir=${XDG_DATA_HOME:-$HOME/.local/share}/sgl-packaging/$(. /etc/os-release && echo "$VERSION_CODENAME")/storytold-effectcraft/orig   # the sources the debs are built from: not a cache
orig=$origdir/effectcraft-$version.tar.gz
vend=$origdir/effectcraft-$version-cargo-home.tar.xz
bd=$dl/deb/build
work=$bd/storytold-effectcraft-$version
repo=https://github.com/storytold/effectcraft
# The CARGO_HOME of an offline build: unpacked from $vend next to the source, outside debian/ (build.sh rsyncs debian/ with --delete).
cargo_home=$work/cargo-home

# The Rust toolchain is the one of RUST_VERSION (package sgl-rust-<major.minor>, scripts/lib/rust.sh), not rustup's. The build still runs in an empty environment (see curl-build.md for why),
# so this is the one place that names where cargo lives.
. "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../../scripts/lib/rust.sh"
cargo_bin=$(sgl_rust_bin) || exit 1
build_env() {
    env -i HOME="$HOME" LOGNAME="${LOGNAME:-$USER}" USER="${USER:-$LOGNAME}" LANG=C.UTF-8 TERM="${TERM:-dumb}" \
        PATH="$cargo_bin:/usr/sbin:/usr/bin:/sbin:/bin" \
        PKG_CONFIG_LIBDIR=/usr/lib/x86_64-linux-gnu/pkgconfig:/usr/lib/pkgconfig:/usr/share/pkgconfig \
        "$@"
}

# Upstream's [patch.crates-io] also names crates that nothing uses (Cargo.lock lists them as [[patch.unused]]).
# `cargo vendor` only keeps the crates that are used, so offline cargo cannot find the patch location of an unused one
# in vendor/ and stops. Drop those patches from Cargo.toml and from Cargo.lock together, so that --locked still holds.
drop_unused_patches() {
    python3 -I - <<'PY'
import re
from pathlib import Path
lock = Path("Cargo.lock")
toml = Path("Cargo.toml")
ltext = lock.read_text()
unused = re.findall(r'\[\[patch\.unused\]\]\nname = "([^"]+)"', ltext)
if not unused:
    print("no unused patches in Cargo.lock")
    raise SystemExit
ltext = re.sub(r'\n\[\[patch\.unused\]\]\nname = "[^"]+"\nversion = "[^"]+"\nsource = "[^"]+"\n', "\n", ltext)
ltext = ltext.rstrip("\n") + "\n"
if "patch.unused" in ltext:
    raise SystemExit("a [[patch.unused]] block has a shape this script does not know")
lock.write_text(ltext)
ttext = toml.read_text()
for name in unused:
    ttext, n = re.subn(r'(?m)^%s = \{ git = [^\n]*\}\n' % re.escape(name), "", ttext)
    if n != 1:
        raise SystemExit("expected exactly one [patch.crates-io] line for %s, found %d" % (name, n))
toml.write_text(ttext)
print("dropped unused patches: " + ", ".join(unused))
PY
}

# Highest `rust-version` among the packages the two programs really need (normal and build dependencies of
# effectcraft and effectcraft-cli, not dev/tools-only crates), compared with the installed rustc. Run inside an
# unpacked tree.
check_toolchain() {
    local meta required have
    meta=$(build_env CARGO_HOME="$cargo_home" cargo metadata --format-version 1 --locked --offline --filter-platform x86_64-unknown-linux-gnu)
    required=$(python3 -I -c '
import json, sys
m = json.loads(sys.stdin.read())
pk = {p["id"]: p for p in m["packages"]}
nodes = {n["id"]: n for n in m["resolve"]["nodes"]}
roots = [p["id"] for p in m["packages"] if p["name"] in ("effectcraft", "effectcraft-cli")]
seen, todo = set(), list(roots)
while todo:
    i = todo.pop()
    if i in seen:
        continue
    seen.add(i)
    for d in nodes[i]["deps"]:
        # dev-dependencies have kind "dev"; keep normal (None) and build kinds
        if any(k["kind"] in (None, "build") for k in d["dep_kinds"]):
            todo.append(d["pkg"])
def ver(s):
    return tuple(int(x) for x in s.split("."))
rows = sorted(((ver(pk[i]["rust_version"]), pk[i]["name"]) for i in seen if pk[i].get("rust_version")))
for v, n in rows[-3:]:
    print("%s\t%s" % (".".join(map(str, v)), n))
print("packages\t%d" % len(seen))
' <<<"$meta")
    have=$(build_env rustc --version | sed -E 's/^rustc ([0-9]+\.[0-9]+(\.[0-9]+)?).*/\1/')
    echo "toolchain: rustc $have ($(sgl_rust_id))"
    echo "strictest rust-version among $(sed -n 's/^packages\t//p' <<<"$required") crates:"
    sed -n '/^packages\t/!p' <<<"$required" | sed 's/^/  /'
    local need
    need=$(sed -n '/^packages\t/!p' <<<"$required" | tail -n 1 | cut -f1)
    if [ -n "$need" ] && [ "$(printf '%s\n%s\n' "$need" "$have" | sort -V | head -n 1)" != "$need" ]; then
        echo "rustc $have is older than the rust-version $need that the dependencies ask for" >&2
        exit 1
    fi
}

# The build environment is the builder's own business: nothing of it (Rust, a compiler) is a dependency of the
# installed package, and Build-Depends does not declare cargo or rustc. Say what is missing here instead of
# failing somewhere inside cargo.
check_prereqs() {
    local miss=()
    build_env sh -c 'command -v cargo >/dev/null && command -v rustc >/dev/null' \
        || miss+=("cargo and rustc (apt-get install sgl-rust-$(sgl_rust_version | cut -d. -f1,2))")
    build_env sh -c 'command -v cc >/dev/null' || miss+=("a C compiler (cc)")
    build_env sh -c 'command -v pkg-config >/dev/null' || miss+=("pkg-config (pkgconf)")
    if [ ${#miss[@]} -gt 0 ]; then
        printf 'missing in the build environment:\n' >&2
        printf '  - %s\n' "${miss[@]}" >&2
        exit 1
    fi
}

case "$cmd" in
fetch)
    mkdir -p "$origdir"
    cd "$origdir"
    [ -f "$orig" ] || env -u LD_LIBRARY_PATH /usr/bin/curl -fsSL -o "$orig" "$repo/archive/refs/tags/v$version.tar.gz"
    # GitHub's tag tarballs are not signed. Tie it to the tag instead: the tarball records the commit it was
    # made from, which must equal the commit the tag points at on the remote.
    # (process substitution: git stops reading after one block, which would make gzip fail under pipefail)
    tar_commit=$(git get-tar-commit-id < <(gzip -dc "$orig"))
    tag_commit=$(git ls-remote "$repo" "refs/tags/v$version^{}" "refs/tags/v$version" | awk 'END{print $1}')
    [ -n "$tar_commit" ] && [ "$tar_commit" = "$tag_commit" ] \
        || { echo "tarball commit '$tar_commit' != tag commit '$tag_commit'" >&2; exit 1; }
    echo "tarball is the tag's commit $tar_commit"
    # Trust on first use for the bytes of the tarball: remember its sha256 next to this script.
    sum=$(sha256sum "$orig" | cut -d' ' -f1)
    if grep -q "  effectcraft-$version.tar.gz\$" "$here/SHA256SUMS" 2>/dev/null; then
        [ "$(grep "  effectcraft-$version.tar.gz\$" "$here/SHA256SUMS" | cut -d' ' -f1)" = "$sum" ] \
            || { echo "sha256 of $orig differs from SHA256SUMS" >&2; exit 1; }
        echo "sha256 matches SHA256SUMS"
    else
        echo "$sum  effectcraft-$version.tar.gz" >> "$here/SHA256SUMS"
        echo "recorded sha256 $sum in SHA256SUMS (first use)"
    fi
    # Fetch every crate of Cargo.lock (registry crates and the git dependencies, all revisions) into a CARGO_HOME of
    # its own, so that `build` needs no network, and snapshot it. The unused [patch] entries are dropped first, as
    # `build` does, so that both see the same set of sources.
    tmp=$(mktemp -d "$dl/fetch.XXXXXX")
    trap 'rm -rf "$tmp"' EXIT
    tar -xzf "$orig" -C "$tmp"
    cd "$tmp/effectcraft-$version"
    drop_unused_patches
    ch=$tmp/cargo-home
    build_env CARGO_HOME="$ch" cargo fetch --locked
    meta=$tmp/metadata.json
    build_env CARGO_HOME="$ch" CARGO_NET_OFFLINE=true cargo metadata --format-version 1 --locked --offline > "$meta"
    # The license tree for gen-crate-licenses.py (it reads vendor/<crate>-<version>/).
    mkdir -p "$tmp/pack"
    python3 -I "$here/snapshot-licenses.py" "$meta" "$(echo "$ch"/registry/cache/*/)" "$tmp/pack/vendor"
    # registry/src is rebuilt from registry/cache by cargo; git checkouts from git/db.
    mkdir -p "$tmp/pack/cargo-home"
    for d in registry git; do
        [ -e "$ch/$d" ] && cp -a "$ch/$d" "$tmp/pack/cargo-home/$d"
    done
    rm -rf "$tmp/pack/cargo-home/registry/src"
    tar -C "$tmp/pack" -cf - cargo-home vendor | xz -T0 -3 > "$vend"
    echo "snapshotted $(find "$tmp/pack/vendor" -mindepth 1 -maxdepth 1 -type d | wc -l) crates into $vend ($(du -h "$vend" | cut -f1))"
    ;;
build)
    [ -f "$orig" ] && [ -f "$vend" ] || { echo "run '$0 fetch $version' first" >&2; exit 1; }
    mkdir -p "$bd"
    cp -f "$orig" "$bd/storytold-effectcraft_$version.orig.tar.gz"
    if [ "$noclean" = 1 ] && [ -d "$work/cargo-home" ]; then
        echo "--no-clean: reusing the work tree $work"
    else
        rm -rf "$work" "$bd/effectcraft-$version"
        # The tag tarball unpacks as effectcraft-<version>; the work tree carries the source package's name.
        tar -xzf "$bd/storytold-effectcraft_$version.orig.tar.gz" -C "$bd"
        mv "$bd/effectcraft-$version" "$work"
        tar -xJf "$vend" -C "$work"
    fi
    # debian/ always comes from here, also in a kept tree.
    rsync -a --delete "$here/debian/" "$work/debian/"
    cd "$work"
    check_prereqs
    drop_unused_patches
    check_toolchain
    # The crates that are really linked in (normal dependencies of the two programs on this platform, with the
    # features the package builds), and their licenses: debian/copyright and debian/vendor-licenses/. It stops
    # the build for a crate whose license it cannot settle.
    {
        for p in effectcraft effectcraft-cli; do
            build_env CARGO_HOME="$cargo_home" CARGO_NET_OFFLINE=true \
                cargo tree --locked --offline -p "$p" -e normal \
                --target x86_64-unknown-linux-gnu --prefix none --format '{p}|{l}'
        done
    } | sort -u > debian/linked-crates.txt
    python3 -I "$here/gen-crate-licenses.py" "$work" "$here/debian/copyright"
    # The binaries record the commit they were built from (the tarball knows it) and the date of this changelog entry.
    commit=$(git get-tar-commit-id < <(gzip -dc "$orig"))
    date=$(date -u -d "$(dpkg-parsechangelog -S Date)" +%Y-%m-%d)
    # -d: Build-Depends cannot see the toolchain of sgl-rust (not named in Build-Depends), so dpkg's dependency check is skipped.
    # -nc: no `clean` first. dh_clean deletes *.orig, which includes the Cargo.toml.orig that every vendored crate
    # lists in its checksum file, and cargo then refuses the vendor directory. The tree is fresh anyway.
    build_env \
        CARGO_HOME="$cargo_home" CARGO_NET_OFFLINE=true \
        EFFECTCRAFT_BUILD_SHA="$commit" EFFECTCRAFT_BUILD_DATE="$date" \
        DEB_BUILD_OPTIONS="nocheck parallel=$(nproc)" \
        dpkg-buildpackage -us -uc -b -d -nc
    echo "debs are in $bd"
    ;;
*)
    echo "usage: $0 fetch|build [version] [--no-clean]" >&2
    exit 2
    ;;
esac
