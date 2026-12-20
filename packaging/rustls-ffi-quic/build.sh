#!/bin/bash
# Build the rustls-ffi-quic debs (rustls-ffi with a C API over rustls::quic, for curl's HTTP/3 over Rustls) from a
# commit of the rustls-ffi-quic repository, with the Rust toolchain of RUST_VERSION (package sgl-rust-<major.minor>, not rustup, not Ubuntu's rustc/cargo).
#
#   build.sh fetch [rev]   make the source tarball of a tag or commit (default: the one named in REV, or main of
#                          the repository), then `cargo vendor` every crate (needs the network for that)
#   build.sh crates   (on the host) make the packages sgl-crate-* of the crates of Cargo.lock, register those that <codename>-crates has not, list them for `build`
#   build.sh build [--no-clean]
#                          fresh unpack (or, with --no-clean, the work tree of the last build), check that the
#                          local rustc is new enough, build offline
#
# debian/ in this directory is the source of truth; the work tree is thrown away on every build. REV names what
# the tarball was made from (the first line: a tag such as v0.15.7+quic1, which keeps its commit alive when main is
# rebased onto a new upstream release; the second: the commit that tag pointed at), so that a build can be repeated.
# The licenses of the Rust crates are settled by ../rustls-ffi/gen-crate-licenses.py, shared with the rustls-ffi
# packaging.
# Layout: ~/.cache/rustls-ffi-quic-dl/{orig,deb/build}. The debs end up in deb/build/. Add them with
#   sgl-reprepro includedeb resolute ~/.cache/rustls-ffi-quic-dl/deb/build/*_<version>-*.deb
set -euo pipefail
# -h/--help: the comment at the top of this file, before anything else is read or done.
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done

here=$(cd "$(dirname "$0")" && pwd)
# --no-clean (build only): keep the work tree of the last build (the unpacked source and its build output), so that
# only what changed is compiled again. Use it when the binaries do not need to be rebuilt (a change to debian/control
# or debian/changelog, say). debian/ is always synced from this directory, also in a kept tree.
noclean=0
args=()
for a in "$@"; do
    if [ "$a" = --no-clean ]; then noclean=1; else args+=("$a"); fi
done
set -- ${args[@]+"${args[@]}"}
nc=()
[ "$noclean" = 1 ] && nc=(-nc)
cmd=${1:-}
# the upstream version of rustls-ffi this is based on (its soname), and the version of this source
version=0.15.7
srcversion=$version+quic4
repo=${RUSTLS_FFI_QUIC_REPO:-$HOME/work/small-gear-lab/rustls-ffi-quic}
dl=${XDG_CACHE_HOME:-$HOME/.cache}/rustls-ffi-quic-dl
origdir=${XDG_DATA_HOME:-$HOME/.local/share}/sgl-packaging/${SGL_CODENAME:-$(. /etc/os-release && echo "$VERSION_CODENAME")}/rustls-ffi-quic/orig   # the sources the debs are built from: not a cache
orig=$origdir/rustls-ffi-quic_$srcversion.orig.tar.xz
vend=$origdir/rustls-ffi-quic_$srcversion-vendor.tar.xz
cratesdir=$(dirname "$origdir")/crates   # the packages sgl-crate-* of this application (made by `crates`)
bd=$dl/deb/build
work=$bd/rustls-ffi-quic-$srcversion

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

# Highest `rust-version` among the packages the library really needs (normal and build dependencies of
# rustls-ffi, not dev/tools-only crates), compared with the installed rustc. Run inside an unpacked tree.
check_toolchain() {
    local meta required have
    meta=$(build_env cargo metadata --format-version 1 --locked --offline --filter-platform x86_64-unknown-linux-gnu)
    # the python reads the metadata from stdin and prints "<minimum>\t<crate that needs it>" lines, strictest last
    required=$(python3 -I -c '
import json, sys
m = json.loads(sys.stdin.read())
pk = {p["id"]: p for p in m["packages"]}
nodes = {n["id"]: n for n in m["resolve"]["nodes"]}
root = next(p["id"] for p in m["packages"] if p["name"] == "rustls-ffi")
seen, todo = set(), [root]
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

# The build environment is the builder's own business: nothing of it (Rust, cargo-c, cmake, a compiler)
# is a dependency of the installed packages, and Build-Depends does not declare it. Say what is missing
# here instead of failing somewhere inside cargo.
check_prereqs() {
    local miss=()
    build_env sh -c 'command -v cargo >/dev/null && command -v rustc >/dev/null' \
        || miss+=("cargo and rustc (apt-get install sgl-rust-$(sgl_rust_version | cut -d. -f1,2))")
    build_env sh -c 'command -v cargo-cinstall >/dev/null' || miss+=("cargo-c (apt-get install cargo-c)")
    build_env sh -c 'command -v cmake >/dev/null' || miss+=("cmake")
    build_env sh -c 'command -v cc >/dev/null' || miss+=("a C compiler (cc)")
    if [ ${#miss[@]} -gt 0 ]; then
        printf 'missing in the build environment:\n' >&2
        printf '  - %s\n' "${miss[@]}" >&2
        exit 1
    fi
}

case "$cmd" in
fetch)
    rev=${2:-$(sed -n '1p' "$here/REV" 2>/dev/null || echo main)}
    if [ ! -d "$repo/.git" ] && [ ! -d "$repo/objects" ]; then
        # no clone of ours on this machine (a build container): a bare clone of the public repository, kept in the cache and brought up to date
        repo=$dl/clone.git
        mkdir -p "$dl"
        if [ -d "$repo" ]; then git -C "$repo" fetch -q --tags origin; else git clone -q --bare https://github.com/small-gear-lab/rustls-ffi-quic.git "$repo"; fi
    fi
    commit=$(git -C "$repo" rev-parse --verify "$rev^{commit}")
    # the source must be what is in the repository, with the Cargo.lock and the version this script expects
    [ "$(git -C "$repo" show "$commit:librustls/Cargo.toml" | sed -n 's/^version = "\(.*\)"/\1/p' | sed -n '1p')" = "$version" ] \
        || { echo "$commit has another rustls-ffi version than $version" >&2; exit 1; }
    mkdir -p "$origdir"
    # `git archive` of a commit is the same bytes every time (the time of every file is the commit's)
    git -C "$repo" archive --format=tar --prefix="rustls-ffi-quic-$srcversion/" "$commit" | xz -9 > "$orig"
    printf '%s\n%s\n' "$rev" "$commit" > "$here/REV"
    echo "source tarball of commit $commit: $orig ($(du -h "$orig" | cut -f1))"
    # Vendor every crate of Cargo.lock so that `build` needs no network. The result is a second tarball.
    mkdir -p "$dl"
    tmp=$(mktemp -d "$dl/vendor.XXXXXX")
    trap 'rm -rf "$tmp"' EXIT
    tar -xJf "$orig" -C "$tmp"
    cd "$tmp/rustls-ffi-quic-$srcversion"
    mkdir -p .cargo
    build_env cargo vendor --locked --versioned-dirs vendor > .cargo/config.toml
    tar -cJf "$vend" vendor .cargo
    echo "vendored $(find vendor -mindepth 1 -maxdepth 1 -type d | wc -l) crates into $vend ($(du -h "$vend" | cut -f1))"
    ;;
crates)
    [ -f "$orig" ] && [ -f "$vend" ] || { echo "run '$0 fetch' first" >&2; exit 1; }
    codename=${SGL_CODENAME:-$(. /etc/os-release && echo "$VERSION_CODENAME")}
    sgl_cargo=${SGL_CARGO:-$(command -v sgl-cargo || true)}
    [ -x "$sgl_cargo" ] || { echo "sgl-cargo is not installed (cargo install --path ~/work/small-gear-lab/sgl-cargo)" >&2; exit 1; }
    mkdir -p "$dl"
    tmp=$(mktemp -d "$dl/crates.XXXXXX")
    trap 'rm -rf "$tmp"' EXIT
    tar -xJf "$orig" -C "$tmp"
    tree=$tmp/rustls-ffi-quic-$srcversion
    tar -xJf "$vend" -C "$tree"
    # what <codename>-crates has already is not made again (a crate of the same name and version is the same crate), only listed for the application
    SGL_REPREPRO_RELEASE=$codename sgl-reprepro list "$codename-crates" | awk '{print $2}' | sort -u > "$tmp/have"
    "$sgl_cargo" debs --app rustls-ffi-quic --vendor "$tree/vendor" --lock "$tree/Cargo.lock" --config "$tree/.cargo/config.toml" --out "$tmp/out" --have "$tmp/have"
    new=("$tmp"/out/crates/*.deb)
    if [ -e "${new[0]}" ]; then
        SGL_REPREPRO_RELEASE=$codename sgl-reprepro includedeb "$codename-crates" "${new[@]}"
    else
        echo "rustls-ffi-quic: every crate is in $codename-crates already"
    fi
    mkdir -p "$cratesdir"
    cp "$tmp/out/apps/rustls-ffi-quic/build-depends.txt" "$tmp/out/apps/rustls-ffi-quic/cargo-config.toml" "$cratesdir/"
    echo "rustls-ffi-quic: $(wc -l < "$cratesdir/build-depends.txt") crate packages in $codename-crates, listed in $cratesdir"
    ;;
build)
    [ -f "$orig" ] && [ -f "$vend" ] || { echo "run '$0 fetch' first" >&2; exit 1; }
    mkdir -p "$bd"
    cp -f "$orig" "$bd/rustls-ffi-quic_$srcversion.orig.tar.xz"
    if [ "$noclean" = 1 ] && [ -d "$work/vendor" ]; then
        echo "--no-clean: reusing the work tree $work"
    else
        rm -rf "$work"
        tar -xJf "$bd/rustls-ffi-quic_$srcversion.orig.tar.xz" -C "$bd"
        tar -xJf "$vend" -C "$work"
    fi
    # --delete: the @SOVER@ names below are made again every time, a kept tree must not hold the old ones too.
    rsync -a --delete "$here/debian/" "$work/debian/"
    # The crates from packages (SGL_USE_CRATES=1 in the build containers, once `crates` has made the list): no vendor/.
    crate_dirs=
    if [ "${SGL_USE_CRATES:-0}" = 1 ] && [ -f "$cratesdir/cargo-config.toml" ] && [ "$noclean" != 1 ]; then
        sudo apt-get install -y --no-install-recommends $(sed 's/ (=.*//; s/,//' "$cratesdir/build-depends.txt")
        rm -rf "$work/vendor" "$work/.cargo"
        mkdir "$work/.cargo"
        cp "$cratesdir/cargo-config.toml" "$work/.cargo/config.toml"
        crate_dirs=$(for d in /usr/share/cargo/sgl-registry /usr/share/cargo/sgl-git/*; do if [ -d "$d" ]; then printf '%s:' "$d"; fi; done)   # only what exists: with no git crate the pattern stays as it is
        # A build.rs that writes below `target/` of its own crate directory finds /usr/share/cargo, root's: those directories are made writable (in this container only).
        for rs in $(rg -l --glob build.rs -e 'from\("target' -e '"target/' /usr/share/cargo 2>/dev/null); do
            sudo install -d -o "$(id -u)" -g "$(id -g)" "$(dirname "$rs")/target"
        done
    fi
    cd "$work"
    check_prereqs
    check_toolchain
    # The library package is named after the soname, which carries the whole upstream version (librustls_quic.so.<version>).
    for f in debian/*@SOVER@*; do mv "$f" "${f//@SOVER@/$version}"; done
    sed -i "s/@SOVER@/$version/g" debian/control debian/rules
    # The crates that are really linked in (normal dependencies of rustls-ffi on this platform, with the features the
    # package builds), and their licenses: debian/copyright and debian/vendor-licenses/. It stops the build for a crate
    # whose license it cannot settle.
    build_env CARGO_HOME="$work/debian/cargo-home" CARGO_NET_OFFLINE=true \
        cargo tree --locked --offline -p rustls-ffi -e normal --features cert_compression \
        --target x86_64-unknown-linux-gnu --prefix none --format '{p}|{l}' | sort -u > debian/linked-crates.txt
    SGL_CRATE_DIRS="$crate_dirs" python3 -I "$here/../rustls-ffi/gen-crate-licenses.py" "$work" "$here/debian/copyright"
    # -d: Build-Depends cannot see rustup's cargo/rustc, so dpkg's dependency check is skipped. The cargo
    # that cargo-c calls comes from PATH (rustup), and CARGO_NET_OFFLINE keeps it away from the network.
    # -nc: no `clean` first. dh_clean deletes *.orig, which includes the Cargo.toml.orig that every vendored crate
    # lists in its checksum file, and cargo then refuses the vendor directory. The tree is fresh anyway.
    build_env \
        CARGO_HOME="$work/debian/cargo-home" CARGO_NET_OFFLINE=true \
        DEB_BUILD_OPTIONS="nocheck parallel=$(nproc)" \
        dpkg-buildpackage -us -uc -b -d -nc
    echo "debs are in $bd"
    ;;
*)
    echo "usage: $0 fetch [rev]|build [--no-clean]" >&2
    exit 2
    ;;
esac
