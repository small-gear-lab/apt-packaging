#!/bin/bash
# Build the patched neovide .deb from source: the Neovide source at a tag plus the patches in ./patches (and the patch of winit in ./winit-patches).
#
#   build.sh fetch [version]             the source tarball of the tag (its embedded commit must be the one the tag points to) into
#                                        $XDG_DATA_HOME/sgl-packaging/neovide/orig/, and next to it the tarball of what the build needs from the network:
#                                        the crates (cargo vendor of the patched tree) and the patched copy of winit
#   build.sh crates [version]            (on the host) make the packages sgl-crate-* of the crates of the vendor tarball, register those that <codename>-crates has not, list them for `build`
#   build.sh build [version] [number]    unpack, patch, build without the network, make the deb. number is the smallgearlab number:
#                                        build.sh build 0.17.7 26.04.1  ->  neovide_0.17.7-1~smallgearlab26.04.1_amd64.deb
#                                        (default: <VERSION_ID of this release>.1)
#
# The patches make --reuse-instance / --new-window / --chdir work on Linux (one process, one window per nvim session), fix drawing with several
# OpenGL windows, add neovide.cycle_window, neovide.open_window and neovide.focus_route, draw images and GIFs, and so on. winit-patches/ holds
# a patch for winit 0.30.13 (Wayland: pass the key press serial with the activation token, so that the focus moves instead of only a
# notification showing); the build uses a patched copy of winit through [patch.crates-io], a directory of the source tree.
# The Rust toolchain is the one of the repository (scripts/lib/rust.sh, sgl-rust: stable, no rustup). The source's rust-toolchain.toml names a
# nightly, but nothing of the source uses an unstable feature (no #![feature]), and only rustup reads that file.
# The one thing that the build still takes from the network is skia's prebuilt binaries, which skia-bindings downloads from GitHub (named by a hash
# of the sources they were made from). The repack of the official binary (build-official.sh) is the fallback.
set -euo pipefail
. "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../../scripts/lib/gh-public.sh"
. "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../../scripts/lib/rust.sh"
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done
args=()
for a in "$@"; do
    if [ "$a" = --no-clean ]; then echo "--no-clean: no effect (the work tree is made again)" >&2; else args+=("$a"); fi
done
set -- ${args[@]+"${args[@]}"}
PATH=$(sgl_rust_bin):$PATH
here=$(cd "$(dirname "$0")" && pwd)
cmd=${1:-}
version=${2:-0.17.7}
codename=${SGL_CODENAME:-$(. /etc/os-release && echo "$VERSION_CODENAME")}
number=${3:-${SGL_BUILD_NUMBER:-$(. /etc/os-release && echo "$VERSION_ID").1}}
deb_version="${version}-1~smallgearlab${number}"
winit_version=0.30.13
dl=${XDG_CACHE_HOME:-$HOME/.cache}/nvim-dl/neovide
origdir=${XDG_DATA_HOME:-$HOME/.local/share}/sgl-packaging/$codename/neovide/orig   # the sources the debs are built from: not a cache
orig=$origdir/neovide-$version.tar.gz
vend=$origdir/neovide-$version-vendor.tar.xz
cratesdir=$(dirname "$origdir")/crates   # the packages sgl-crate-* of neovide (made by `crates`)
work=$dl/patched-$version
maintainer='small-gear-lab <289302950+marie-222@users.noreply.github.com>'
curl() { env -u LD_LIBRARY_PATH /usr/bin/curl -fsSL "$@"; }

# the hash of all the patches: the vendor tarball is made for the tree that they make, and is valid for that one only
patches_id() { cat "$here"/patches/*.patch "$here"/winit-patches/*.patch | sha256sum | cut -d' ' -f1; }

# Neovide's patches on the tree in $1 (a git repository is made of it to apply them in order)
patch_tree() {
    ( cd "$1"
      git init -q . && git add -A >/dev/null && git -c user.name=build -c user.email=build@localhost commit -q -m base
      for p in "$here"/patches/*.patch; do
          echo "  $(basename "$p")"
          git apply --index "$p"
      done )
}

# winit is taken from the copy in the tree ($1/winit-<version>), through [patch.crates-io]. Older sources have the table already (nvim-rs); 0.17.4 and later have none.
point_winit_at_the_copy() {
    ( cd "$1"
      if grep -q '^\[patch.crates-io\]' Cargo.toml; then
          sed -i "/^\[patch.crates-io\]/a winit = { path = \"winit-$winit_version\" }" Cargo.toml
      else
          printf '\n[patch.crates-io]\nwinit = { path = "winit-%s" }\n' "$winit_version" >> Cargo.toml
      fi
      grep -q "winit = { path" Cargo.toml || { echo "winit patch was not added to Cargo.toml" >&2; exit 1; } )
}

case "$cmd" in
fetch)
    mkdir -p "$origdir" "$dl"
    [ -f "$orig" ] || curl -o "$orig" "https://github.com/neovide/neovide/archive/refs/tags/$version.tar.gz"
    echo "== source at the tag"
    embedded=$(set +o pipefail; gzip -dc "$orig" | git get-tar-commit-id)
    ref=$(ghapi "repos/neovide/neovide/git/ref/tags/$version" '.object.type + " " + .object.sha')
    if [ "${ref%% *}" = tag ]; then
        tagged=$(ghapi "repos/neovide/neovide/git/tags/${ref#* }" .object.sha)
    else
        tagged=${ref#* }
    fi
    [ "$embedded" = "$tagged" ] || { echo "source tarball commit $embedded != tag commit $tagged" >&2; exit 1; }
    echo "source ok: $version = $tagged"
    # trust on first use for the bytes of the tarball: remember its sha256 next to this script
    sum=$(sha256sum "$orig" | cut -d' ' -f1)
    if grep -q "  neovide-$version.tar.gz\$" "$here/SHA256SUMS" 2>/dev/null; then
        [ "$(grep "  neovide-$version.tar.gz\$" "$here/SHA256SUMS" | cut -d' ' -f1)" = "$sum" ] || { echo "sha256 of $orig differs from SHA256SUMS" >&2; exit 1; }
        echo "sha256 matches SHA256SUMS"
    else
        echo "$sum  neovide-$version.tar.gz" >> "$here/SHA256SUMS"
        echo "recorded sha256 $sum in SHA256SUMS (first use)"
    fi
    echo "== vendor the crates of the patched tree"
    tmp=$(mktemp -d "$dl/vendor.XXXXXX")
    trap 'rm -rf "$tmp"' EXIT
    src=$tmp/src
    mkdir -p "$src"
    tar -xzf "$orig" -C "$src" --strip-components=1
    echo "== patches"
    patch_tree "$src"
    cd "$src"
    # the copy of winit that is patched: the version of the lock file, from the registry
    locked=$(awk '/^name = "winit"$/ { f = 1; next } f && /^version = / { gsub(/"/, "", $3); print $3; exit }' Cargo.lock)
    [ "$locked" = "$winit_version" ] || { echo "winit in Cargo.lock is '$locked', the patch is for $winit_version" >&2; exit 1; }
    # not --locked: the patches add dependencies (images, GIFs, SVG), which the lock file of the tag does not have. They are resolved here, once, and the
    # Cargo.lock that results is in the vendor tarball: the build uses that one, so the versions are fixed from now on
    cargo fetch
    winit_src=$(ls -d "${CARGO_HOME:-$HOME/.cargo}"/registry/src/*/winit-$winit_version | sed -n 1p)
    [ -d "$winit_src" ] || { echo "winit-$winit_version is not in the cargo registry" >&2; exit 1; }
    cp -r "$winit_src" "winit-$winit_version"
    chmod -R u+w "winit-$winit_version"
    echo "== winit (patched copy)"
    for p in "$here"/winit-patches/*.patch; do
        echo "  $(basename "$p")"
        patch -d "winit-$winit_version" -p1 --no-backup-if-mismatch < "$p"
    done
    point_winit_at_the_copy "$src"
    mkdir -p .cargo
    # --versioned-dirs: every directory gets its version (vendor/xml-0.8.10/): without it a crate with a single version is vendor/xml/, which macros that look for a `../xml` take for theirs
    cargo vendor --versioned-dirs vendor > .cargo/config.toml
    patches_id > PATCHES.sha256
    tar --sort=name --owner=0 --group=0 --numeric-owner --mtime=@1700000000 -cJf "$vend" vendor .cargo Cargo.lock "winit-$winit_version" PATCHES.sha256
    echo "vendored $(find vendor -mindepth 1 -maxdepth 1 -type d | wc -l) crates into $vend ($(du -h "$vend" | cut -f1))"
    ;;
crates)
    [ -f "$vend" ] || { echo "run '$0 fetch $version' first" >&2; exit 1; }
    sgl_cargo=${SGL_CARGO:-$(command -v sgl-cargo || true)}
    [ -x "$sgl_cargo" ] || { echo "sgl-cargo is not installed (cargo install --path ~/work/small-gear-lab/sgl-cargo)" >&2; exit 1; }
    mkdir -p "$dl"
    tmp=$(mktemp -d "$dl/crates.XXXXXX")
    trap 'rm -rf "$tmp"' EXIT
    # the vendor tarball has what is needed: the vendor/ of the patched tree, its Cargo.lock and the config (the patched copy of winit is a path dependency of the tree: not a crate package)
    tar -xJf "$vend" -C "$tmp"
    # what <codename>-crates has already is not made again (a crate of the same name and version is the same crate), only listed for neovide
    SGL_REPREPRO_RELEASE=$codename sgl-reprepro list "$codename-crates" | awk '{print $2}' | sort -u > "$tmp/have"
    "$sgl_cargo" debs --app neovide --vendor "$tmp/vendor" --lock "$tmp/Cargo.lock" --config "$tmp/.cargo/config.toml" --out "$tmp/out" --have "$tmp/have"
    new=("$tmp"/out/crates/*.deb)
    if [ -e "${new[0]}" ]; then
        SGL_REPREPRO_RELEASE=$codename sgl-reprepro includedeb "$codename-crates" "${new[@]}"
    else
        echo "neovide: every crate is in $codename-crates already"
    fi
    mkdir -p "$cratesdir"
    cp "$tmp/out/apps/neovide/build-depends.txt" "$tmp/out/apps/neovide/cargo-config.toml" "$cratesdir/"
    echo "neovide: $(wc -l < "$cratesdir/build-depends.txt") crate packages in $codename-crates, listed in $cratesdir"
    ;;
build)
    [ -f "$orig" ] && [ -f "$vend" ] || { echo "run '$0 fetch $version' first" >&2; exit 1; }
    rm -rf "$work"
    mkdir -p "$work/src" "$work/root/DEBIAN" "$work/out"
    tar -xzf "$orig" -C "$work/src" --strip-components=1
    echo "== patches"
    patch_tree "$work/src"
    cd "$work/src"
    tar -xJf "$vend"
    [ "$(cat PATCHES.sha256)" = "$(patches_id)" ] || { echo "the patches are not the ones of $vend: run '$0 fetch $version' again (after removing that file)" >&2; exit 1; }
    point_winit_at_the_copy "$work/src"
    # The crates from packages (SGL_USE_CRATES=1 in the build containers, once `crates` has made the list): no vendor/. The compiled crates stay between builds, in a target
    # directory of neovide's own (its profile, lto fat, is not the one of the others): the source tree is made again each time, and a build that only changes a patch compiles the patched crates.
    if [ "${SGL_USE_CRATES:-0}" = 1 ] && [ -f "$cratesdir/cargo-config.toml" ]; then
        sudo apt-get install -y --no-install-recommends $(sed 's/ (=.*//; s/,//' "$cratesdir/build-depends.txt")
        rm -rf vendor .cargo
        mkdir .cargo
        cp "$cratesdir/cargo-config.toml" .cargo/config.toml
        mkdir -p "$dl/target"
        rm -rf target
        ln -s "$dl/target" target
        # A build.rs that writes below `target/` of its own crate directory finds /usr/share/cargo, root's: those directories are made writable (in this container only).
        for rs in $(rg -l --glob build.rs -e 'from\("target' -e '"target/' /usr/share/cargo 2>/dev/null); do
            sudo install -d -o "$(id -u)" -g "$(id -g)" "$(dirname "$rs")/target"
        done
        echo "== cargo build --release (the crates are packages)"
    else
        echo "== cargo build --release (the crates are in vendor/)"
    fi
    cargo build --release --frozen --offline

root=$work/root
echo "== stage"
install -d -m 755 "$root/usr/bin" "$root/usr/share/applications" "$root/usr/share/doc/neovide" \
    "$root/usr/share/icons/hicolor/scalable/apps"
install -m 755 target/release/neovide "$root/usr/bin/neovide"
install -m 644 assets/neovide.desktop "$root/usr/share/applications/neovide.desktop"
install -m 644 assets/neovide.svg "$root/usr/share/icons/hicolor/scalable/apps/neovide.svg"
for s in 16x16 32x32 48x48 256x256; do
    install -D -m 644 "assets/neovide-$s.png" "$root/usr/share/icons/hicolor/$s/apps/neovide.png"
done
install -m 644 LICENSE "$root/usr/share/doc/neovide/LICENSE"
install -d -m 755 "$root/usr/share/doc/neovide/patches"
install -m 644 "$here"/patches/*.patch "$root/usr/share/doc/neovide/patches/"
install -d -m 755 "$root/usr/share/doc/neovide/winit-patches"
install -m 644 "$here"/winit-patches/*.patch "$root/usr/share/doc/neovide/winit-patches/"
gzip -9n -c > "$root/usr/share/doc/neovide/changelog.Debian.gz" <<EOF
neovide ($deb_version) $codename; urgency=medium

  * Build of Neovide $version from source with patches: --reuse-instance, --new-window and --chdir on
    Linux, per-window OpenGL context switching, neovide.cycle_window, neovide.open_window,
    neovide.focus_route, and a winit patch for Wayland focus.

 -- $maintainer  $(date -R)
EOF

cat > "$root/usr/share/doc/neovide/copyright" <<EOF
Source: https://github.com/neovide/neovide (tag $version, with the patches in /usr/share/doc/neovide/patches)

Files: *
Copyright: the Neovide authors
License: MIT
 The full text is in /usr/share/doc/neovide/LICENSE.

The binary is statically linked and contains Rust crates and other components under their own licenses;
those licenses are not enumerated in this package.
EOF

cat > "$root/DEBIAN/control" <<EOF
Package: neovide
Version: $deb_version
Architecture: amd64
Maintainer: $maintainer
Section: editors
Priority: optional
Homepage: https://neovide.dev/
Depends: neovim (>= 0.10), libc6 (>= 2.35), libstdc++6 (>= 12), libgcc-s1, libfontconfig1,
 libwayland-client0, libwayland-egl1, libxkbcommon0, libxkbcommon-x11-0, libx11-6, libx11-xcb1, libxcursor1,
 libxi6, libxcb1, libegl1, libgl1
Description: No Nonsense Neovim Client in Rust (multi-window patches)
 Neovide is a GUI frontend for Neovim: GPU-accelerated rendering, smooth
 cursor and scroll animations, and ligature support.
 .
 This build adds Linux support for --reuse-instance, --new-window and --chdir
 (several windows in one process), draws each OpenGL window in its own context and can move the
 focus between windows, open windows and focus a chosen one (neovide.cycle_window, open_window,
 focus_route; on Wayland through a patched winit).
EOF

find "$root" -type d -exec chmod 755 {} +
find "$root" -type f ! -perm /111 -exec chmod 644 {} +

echo "== build"
deb="$work/out/neovide_${deb_version}_amd64.deb"
dpkg-deb --root-owner-group --build "$root" "$deb"
echo "== smoke test"
env -i PATH=/usr/bin:/bin "$root/usr/bin/neovide" --version
echo "== done"
echo "$deb"
    ;;
*)
    echo "usage: $0 fetch|build [version] [number]" >&2
    exit 2
    ;;
esac
