#!/bin/bash
# Build the storytold-vectorcraft debs (the VectorCraft image editor and vectorcraft-cli, with its MCP server) from the upstream
# release tag, with the Rust toolchain of RUST_VERSION (package sgl-rust-<major.minor>, not rustup, not Ubuntu's rustc/cargo).
#
#   build.sh fetch [version]   download the tag tarball, check it, then `cargo vendor` every crate
#                              (needs the network; the only step that does)
#   build.sh crates [version]  (on the host) make the packages sgl-crate-* of the crates of Cargo.lock, register those that <codename>-crates has not, list them for `build`
#   build.sh build [version] [--no-clean]
#                              fresh unpack (or, with --no-clean, the work tree of the last build), check that the
#                              local rustc is new enough, build offline
#
# debian/ in this directory is the source of truth; the work tree is thrown away on every build.
# Layout: ~/.cache/vectorcraft-dl/{orig,deb/build,log}. The deb ends up in deb/build/. Add it with
#   sgl-reprepro includedeb resolute-testing ~/.cache/vectorcraft-dl/deb/build/storytold-vectorcraft*_<version>-*.deb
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
version=${2:-0.24.1}
dl=${XDG_CACHE_HOME:-$HOME/.cache}/vectorcraft-dl
origdir=${XDG_DATA_HOME:-$HOME/.local/share}/sgl-packaging/${SGL_CODENAME:-$(. /etc/os-release && echo "$VERSION_CODENAME")}/storytold-vectorcraft/orig   # the sources the debs are built from: not a cache
orig=$origdir/vectorcraft-$version.tar.gz
vend=$origdir/vectorcraft-$version-vendor.tar.xz
cratesdir=$(dirname "$origdir")/crates   # the packages sgl-crate-* of this application (made by `crates`)
# debian/patches/ (quilt format; scripts/align-lock.sh makes the patch that puts the crates in the versions that the other storytold applications use, effectcraft has make-lock-patch.sh too):
# patches of Cargo.toml, Cargo.lock and a source file that the crates need. build applies them with dpkg-source --before-build (dpkg-buildpackage does not apply them again);
# fetch and crates, which have no debian/ tree, apply the series with patch.
apply_lock_patches() {
    local p
    [ -f "$here/debian/patches/series" ] || return 0
    while read -r p; do
        [ -n "$p" ] || continue
        patch -d "$1" -p1 --no-backup-if-mismatch -s < "$here/debian/patches/$p"
    done < "$here/debian/patches/series"
}
lock_patches_sum() { [ -f "$here/debian/patches/series" ] || return 0; cat "$here/debian/patches/series" "$here"/debian/patches/*.patch | sha256sum | cut -d' ' -f1; }   # empty for no patch
bd=$dl/deb/build
work=$bd/storytold-vectorcraft-$version
repo=https://github.com/storytold/vectorcraft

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
# vectorcraft and vectorcraft-cli, not dev/tools-only crates), compared with the installed rustc. Run inside an
# unpacked tree.
check_toolchain() {
    local meta required have
    meta=$(build_env cargo metadata --format-version 1 --locked --offline --filter-platform x86_64-unknown-linux-gnu)
    required=$(python3 -I -c '
import json, sys
m = json.loads(sys.stdin.read())
pk = {p["id"]: p for p in m["packages"]}
nodes = {n["id"]: n for n in m["resolve"]["nodes"]}
roots = [p["id"] for p in m["packages"] if p["name"] in ("vectorcraft", "vectorcraft-cli")]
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
    mkdir -p "$origdir" "$dl"
    # the orig and the vendor tarball of a version are made once (the vendor of a tag does not change): REFETCH=1 makes them again
    if [ -f "$orig" ] && [ -f "$vend" ] && [ "${REFETCH:-0}" != 1 ] && [ "$(tar -xJOf "$vend" .lock-patches-sha256 2>/dev/null || true)" = "$(lock_patches_sum)" ]; then
        echo "$orig and $vend are there (REFETCH=1 makes them again)"; exit 0
    fi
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
    if grep -q "  vectorcraft-$version.tar.gz\$" "$here/SHA256SUMS" 2>/dev/null; then
        [ "$(grep "  vectorcraft-$version.tar.gz\$" "$here/SHA256SUMS" | cut -d' ' -f1)" = "$sum" ] \
            || { echo "sha256 of $orig differs from SHA256SUMS" >&2; exit 1; }
        echo "sha256 matches SHA256SUMS"
    else
        echo "$sum  vectorcraft-$version.tar.gz" >> "$here/SHA256SUMS"
        echo "recorded sha256 $sum in SHA256SUMS (first use)"
    fi
    # Vendor every crate of Cargo.lock so that `build` needs no network. The result is a second tarball.
    # Git dependencies (the storytold family of egui and winit) are vendored too; cargo vendor writes the
    # source replacement for them into .cargo/config.toml.
    tmp=$(mktemp -d "$dl/vendor.XXXXXX")
    trap 'rm -rf "$tmp"' EXIT
    tar -xzf "$orig" -C "$tmp"
    cd "$tmp/vectorcraft-$version"
    apply_lock_patches .
    mkdir -p .cargo
    # --versioned-dirs: every directory gets its version (vendor/xml-0.8.10/). Without it a crate with a single
    # version is vendor/xml/, which the zbus-lockstep macros of atspi-common take for their `../xml` directory of
    # D-Bus XML files and panic on its LICENSE ("File has no extension").
    build_env cargo vendor --locked --versioned-dirs vendor > .cargo/config.toml
    lock_patches_sum > .lock-patches-sha256
    tar -cJf "$vend" vendor .cargo .lock-patches-sha256
    echo "vendored $(find vendor -mindepth 1 -maxdepth 1 -type d | wc -l) crates into $vend ($(du -h "$vend" | cut -f1))"
    ;;
crates)
    [ -f "$orig" ] && [ -f "$vend" ] || { echo "run '$0 fetch $version' first" >&2; exit 1; }
    codename=${SGL_CODENAME:-$(. /etc/os-release && echo "$VERSION_CODENAME")}
    sgl_cargo=${SGL_CARGO:-$(command -v sgl-cargo || true)}
    [ -x "$sgl_cargo" ] || { echo "sgl-cargo is not installed (cargo install --path ~/work/small-gear-lab/sgl-cargo)" >&2; exit 1; }
    mkdir -p "$dl"
    tmp=$(mktemp -d "$dl/crates.XXXXXX")
    trap 'rm -rf "$tmp"' EXIT
    tar -xzf "$orig" -C "$tmp"
    tree=$tmp/vectorcraft-$version
    tar -xJf "$vend" -C "$tree"
    apply_lock_patches "$tree"
    # Is the Cargo.lock still in the versions that the other storytold applications use? They move too: say what could be moved (scripts/align-lock.sh makes the patch again).
    # A warning: the build is right either way, only the compiled crates are not shared. STRICT_ALIGN=1 stops here.
    left=$(python3 -I "$here/../../scripts/align-lock.py" "$codename" "$tree/Cargo.lock" "$cratesdir" | sed '/^#/d')
    if [ -n "$left" ]; then
        echo "storytold-vectorcraft: $(echo "$left" | wc -l) crates could be in the version that the other storytold applications use (scripts/align-lock.sh packaging/storytold-vectorcraft):" >&2
        echo "$left" | sed 's/^/  /' >&2
        [ "${STRICT_ALIGN:-0}" != 1 ] || exit 1
    fi
    # what <codename>-crates has already is not made again (a crate of the same name and version is the same crate), only listed for the application
    SGL_REPREPRO_RELEASE=$codename sgl-reprepro list "$codename-crates" | awk '{print $2}' | sort -u > "$tmp/have"
    "$sgl_cargo" debs --app storytold-vectorcraft --vendor "$tree/vendor" --lock "$tree/Cargo.lock" --config "$tree/.cargo/config.toml" --out "$tmp/out" --have "$tmp/have"
    new=("$tmp"/out/crates/*.deb)
    if [ -e "${new[0]}" ]; then
        SGL_REPREPRO_RELEASE=$codename sgl-reprepro includedeb "$codename-crates" "${new[@]}"
    else
        echo "storytold-vectorcraft: every crate is in $codename-crates already"
    fi
    mkdir -p "$cratesdir"
    cp "$tmp/out/apps/storytold-vectorcraft/build-depends.txt" "$tmp/out/apps/storytold-vectorcraft/cargo-config.toml" "$cratesdir/"
    echo "storytold-vectorcraft: $(wc -l < "$cratesdir/build-depends.txt") crate packages in $codename-crates, listed in $cratesdir"
    ;;
build)
    [ -f "$orig" ] && [ -f "$vend" ] || { echo "run '$0 fetch $version' first" >&2; exit 1; }
    mkdir -p "$bd"
    cp -f "$orig" "$bd/storytold-vectorcraft_$version.orig.tar.gz"
    if [ "$noclean" = 1 ] && [ -d "$work/vendor" ]; then
        echo "--no-clean: reusing the work tree $work"
    else
        rm -rf "$work" "$bd/vectorcraft-$version"
        # The tag tarball unpacks as vectorcraft-<version>; the work tree carries the source package's name.
        tar -xzf "$bd/storytold-vectorcraft_$version.orig.tar.gz" -C "$bd"
        mv "$bd/vectorcraft-$version" "$work"
        tar -xJf "$vend" -C "$work"
    fi
    # debian/ always comes from here, also in a kept tree.
    rsync -a --delete "$here/debian/" "$work/debian/"
    # The crates from packages (SGL_USE_CRATES=1 in the build containers, once `crates` has made the list): no vendor/, and the same path for the crates of every application.
    # The profile of the components of COSMIC (lto thin, opt-level 3, unwind) with their codegen-units (16, the default of cargo; upstream says 1): the same profile makes the same
    # compiled crates, which are shared with them (cargo gives a crate another hash for each of them).
    use_crates=0
    profile=()
    crate_dirs=
    if [ "${SGL_USE_CRATES:-0}" = 1 ] && [ -f "$cratesdir/cargo-config.toml" ] && [ "$noclean" != 1 ]; then
        use_crates=1
        sudo apt-get install -y --no-install-recommends $(sed 's/ (=.*//; s/,//' "$cratesdir/build-depends.txt")
        rm -rf "$work/vendor" "$work/.cargo"
        mkdir "$work/.cargo"
        cp "$cratesdir/cargo-config.toml" "$work/.cargo/config.toml"
        crate_dirs=$(for d in /usr/share/cargo/sgl-registry /usr/share/cargo/sgl-git/*; do if [ -d "$d" ]; then printf '%s:' "$d"; fi; done)   # only what exists: with no git crate the pattern stays as it is
        # One target directory for every application that takes its crates from packages (the one of the components of COSMIC): a crate is compiled once, whoever needs it first.
        # The work tree is thrown away at every build, and its target/ with it: this is where the compiled crates stay. rules install from target/release/, which is this link.
        cache=${XDG_CACHE_HOME:-$HOME/.cache}/cosmic-dl/target/shared
        mkdir -p "$cache"
        rm -rf "$work/target"
        ln -s "$cache" "$work/target"
        profile=(CARGO_PROFILE_RELEASE_LTO=thin CARGO_PROFILE_RELEASE_OPT_LEVEL=3 CARGO_PROFILE_RELEASE_PANIC=unwind CARGO_PROFILE_RELEASE_CODEGEN_UNITS=16)
        # A build.rs that writes below `target/` of its own crate directory finds /usr/share/cargo, root's: those directories are made writable (in this container only).
        for rs in $(rg -l --glob build.rs -e 'from\("target' -e '"target/' /usr/share/cargo 2>/dev/null); do
            sudo install -d -o "$(id -u)" -g "$(id -g)" "$(dirname "$rs")/target"
        done
    fi
    cd "$work"
    # the patches of debian/patches (the lock in the versions of the other applications), now: the licenses and cargo metadata below need them; dpkg-buildpackage finds them applied
    dpkg-source --before-build .
    check_prereqs
    drop_unused_patches
    check_toolchain
    # The crates that are really linked in (normal dependencies of the two programs on this platform, with the
    # features the package builds), and their licenses: debian/copyright and debian/vendor-licenses/. It stops
    # the build for a crate whose license it cannot settle.
    {
        for p in vectorcraft vectorcraft-cli; do
            build_env CARGO_HOME="$work/debian/cargo-home" CARGO_NET_OFFLINE=true \
                cargo tree --locked --offline -p "$p" -e normal \
                --target x86_64-unknown-linux-gnu --prefix none --format '{p}|{l}'
        done
    } | sort -u > debian/linked-crates.txt
    SGL_CRATE_DIRS="$crate_dirs" python3 -I "$here/gen-crate-licenses.py" "$work" "$here/debian/copyright"
    # The binaries record the commit they were built from (the tarball knows it) and the date of this changelog entry.
    commit=$(git get-tar-commit-id < <(gzip -dc "$orig"))
    date=$(date -u -d "$(dpkg-parsechangelog -S Date)" +%Y-%m-%d)
    # -d: Build-Depends cannot see the toolchain of sgl-rust (not named in Build-Depends), so dpkg's dependency check is skipped.
    # -nc: no `clean` first. dh_clean deletes *.orig, which includes the Cargo.toml.orig that every vendored crate
    # lists in its checksum file, and cargo then refuses the vendor directory. The tree is fresh anyway.
    build_env \
        ${profile[@]+"${profile[@]}"} \
        CARGO_HOME="$work/debian/cargo-home" CARGO_NET_OFFLINE=true \
        VECTORCRAFT_BUILD_SHA="$commit" VECTORCRAFT_BUILD_DATE="$date" \
        DEB_BUILD_OPTIONS="nocheck parallel=$(nproc)" \
        dpkg-buildpackage -us -uc -b -d -nc
    echo "debs are in $bd"
    ;;
*)
    echo "usage: $0 fetch|build [version] [--no-clean]" >&2
    exit 2
    ;;
esac
