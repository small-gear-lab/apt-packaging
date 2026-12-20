#!/bin/bash
# Build one COSMIC component (cosmic-comp, cosmic-session, ...) as a deb from the tag tarball of its release in the
# pop-os repository (epoch-<version>), with the Rust toolchain of RUST_VERSION (package sgl-rust-<major.minor>, not rustup, not Ubuntu's rustc/cargo).
#
#   build.sh fetch <component>   download https://github.com/pop-os/<component>/archive/refs/tags/epoch-<version>.tar.gz
#                                (<version> is the upstream version in debian/<component>/changelog), check that the
#                                tarball is the commit the tag points at and that its sha256 is the one in SHA256SUMS
#                                (recorded on first use), `cargo vendor` every crate, and write
#                                ~/.cache/cosmic-dl/orig/<component>_<version>.orig.tar.xz
#                                (needs the network; the only step that does)
#   build.sh build <component> [--no-clean | --fresh-target]
#                                fresh unpack of that tarball, debian/<component>/ copied in, build offline
#                                The compiled crates are kept between builds (see "Kept target directory" in the build step of this script).
#                                --fresh-target drops them for this component first. --no-clean keeps the whole work
#                                tree of the last build instead (its debian/ is still copied in again): use it only when
#                                nothing but debian/ metadata changed. A change of the source or of a patch is not that:
#                                the tree would still have the old source and the old patch applied.
#   build.sh crates <component>  (on the host: it needs sgl-cargo and sgl-reprepro) make a package of every crate of that tarball (sgl-cargo), register them in
#                                the suite <codename>-crates of the repository of the release, and keep the list of them (build-depends.txt) and the cargo
#                                config that goes with them in $XDG_DATA_HOME/sgl-packaging/<codename>/cosmic/crates/<component>/. Then `build` in the container of
#                                that release installs those crates (apt) and builds with no vendor/, and a target directory that all the components share:
#                                a crate that another component compiled is not compiled again (docs/sgl-cargo.md). cosmic-comp stays with its vendor/ (the
#                                variant of cosmic-protocols that it patches comes in a later step).
#   build.sh diff <component>    what debian/<component>/ here changes in the debian/ that upstream ships in the
#                                same tarball (needs only the tarball that `fetch` downloaded: works offline)
#
# SGL_COSMIC_FLAGS="-fno-span-windows"   (environment of `build`) switches a feature of a patch off for this build, in the way of a compiler flag: `-fno-<feature>` leaves the
#                                patch of that feature out (it is dropped from the series of the work tree; the files in this directory stay), `-f<feature>` is the default (on).
#                                A patch names its feature in its header, `X-Sgl-Feature: <feature>`; an unknown feature is an error. Several flags are separated by spaces.
#                                cosmic-comp has: span-windows (a floating window that reaches into another output is drawn there as well; patches/0005).
#                                The version of the deb is the same either way (debian/changelog says what the patches are).
#
# debian/<component>/ in this directory is the source of truth (it started as upstream's debian/, which is for
# Pop!_OS, and is changed for Ubuntu 26.04); the work tree is thrown away on every build.
# The version is the COSMIC Epoch release (epoch-1.12.0 -> 1.12.0-1~smallgearlab<N>), not the crate's own version.
# cosmic-ext-applet-runcat is the exception: its own releases, v0.1.0 -> 0.1.0-1~smallgearlab<N>.
# The debs end up in ~/.cache/cosmic-dl/out/. Add them with
#   sgl-reprepro includedeb resolute ~/.cache/cosmic-dl/out/<package>_<version>_*.deb
set -euo pipefail
# -h/--help: the comment at the top of this file, before anything else is read or done.
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done

here=$(cd "$(dirname "$0")" && pwd)
noclean=0
freshtarget=0
args=()
for a in "$@"; do
    case "$a" in
    --no-clean) noclean=1 ;;
    --fresh-target) freshtarget=1 ;;
    *) args+=("$a") ;;
    esac
done
set -- ${args[@]+"${args[@]}"}
nc=()
[ "$noclean" = 1 ] && nc=(-nc)
cmd=${1:-}
comp=${2:-}
[ -n "$comp" ] && [ -d "$here/debian/$comp" ] || { echo "usage: $0 fetch|build|diff <component> [--no-clean | --fresh-target]   (see --help)" >&2; exit 2; }

dl=${XDG_CACHE_HOME:-$HOME/.cache}/cosmic-dl
codename=${SGL_CODENAME:-$(. /etc/os-release && echo "$VERSION_CODENAME")}   # SGL_CODENAME: the release that the host works for (crates)
origdir=${XDG_DATA_HOME:-$HOME/.local/share}/sgl-packaging/$codename/cosmic/orig   # the sources the debs are built from: not a cache
cratesdir=${XDG_DATA_HOME:-$HOME/.local/share}/sgl-packaging/$codename/cosmic/crates/$comp
out=$dl/out
cl=$here/debian/$comp/changelog
full=$(dpkg-parsechangelog -l "$cl" -S Version)          # 1.12.0-1~smallgearlab1
upstream=${full%-*}                                       # 1.12.0
# The upstream repository is named like the component and a release is the tag epoch-<version>, except for these.
tag=epoch-$upstream
case "$comp" in
pop-launcher) repo=https://github.com/pop-os/launcher ;;
# not part of COSMIC Epoch: an applet of our own, released as v<version>
cosmic-ext-applet-runcat) repo=https://github.com/small-gear-lab/$comp; tag=v$upstream ;;
*) repo=https://github.com/pop-os/$comp ;;
esac
tarball=$dl/src/$comp-$tag.tar.gz
orig=$origdir/${comp}_$upstream.orig.tar.xz
bd=$dl/deb/$comp-$upstream
work=$bd/$comp-$upstream

# The Rust toolchain is the one of RUST_VERSION (package sgl-rust-<major.minor>, scripts/lib/rust.sh), not rustup's. The build runs in an empty environment, so this is the one place that names
# where cargo lives.
. "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../../scripts/lib/rust.sh"
cargo_bin=$(sgl_rust_bin) || exit 1
build_env() {
    env -i HOME="$HOME" LOGNAME="${LOGNAME:-$USER}" USER="${USER:-$LOGNAME}" LANG=C.UTF-8 TERM="${TERM:-dumb}" \
        PATH="$cargo_bin:/usr/sbin:/usr/bin:/sbin:/bin" \
        PKG_CONFIG_LIBDIR=/usr/lib/x86_64-linux-gnu/pkgconfig:/usr/lib/pkgconfig:/usr/share/pkgconfig \
        "$@"
}

case "$cmd" in
fetch)
    mkdir -p "$dl/src" "$origdir"
    # the orig of a release is made once (the vendor of a tag does not change): REFETCH=1 makes it again
    if [ -f "$orig" ] && [ "${REFETCH:-0}" != 1 ]; then echo "$orig is there (REFETCH=1 makes it again)"; exit 0; fi
    [ -f "$tarball" ] || env -u LD_LIBRARY_PATH /usr/bin/curl -fsSL -o "$tarball" "$repo/archive/refs/tags/$tag.tar.gz"
    # GitHub's tag tarballs are not signed. Tie it to the tag instead: the tarball records the commit it was
    # made from, which must equal the commit the tag points at on the remote.
    # (process substitution: git stops reading after one block, which would make gzip fail under pipefail)
    tar_commit=$(git get-tar-commit-id < <(gzip -dc "$tarball"))
    tag_commit=$(git ls-remote "$repo" "refs/tags/$tag^{}" "refs/tags/$tag" | awk 'END{print $1}')
    [ -n "$tar_commit" ] && [ "$tar_commit" = "$tag_commit" ] \
        || { echo "tarball commit '$tar_commit' != tag commit '$tag_commit'" >&2; exit 1; }
    echo "tarball is the commit $tar_commit of $tag"
    # Trust on first use for the bytes of the tarball: remember its sha256 next to this script.
    name=$comp-$tag.tar.gz
    sum=$(sha256sum "$tarball" | cut -d' ' -f1)
    if rg -q -- "  $name\$" "$here/SHA256SUMS" 2>/dev/null; then
        [ "$(rg -- "  $name\$" "$here/SHA256SUMS" | cut -d' ' -f1)" = "$sum" ] \
            || { echo "sha256 of $tarball differs from SHA256SUMS" >&2; exit 1; }
        echo "sha256 matches SHA256SUMS"
    else
        echo "$sum  $name" >> "$here/SHA256SUMS"
        echo "recorded sha256 $sum in SHA256SUMS (first use)"
    fi
    mkdir -p "$dl"
    tmp=$(mktemp -d "$dl/fetch.XXXXXX")
    trap 'rm -rf "$tmp"' EXIT
    tree=$tmp/$comp-$upstream
    mkdir "$tree"
    tar -xzf "$tarball" -C "$tree" --strip-components=1
    rm -rf "$tree/debian"       # ours replaces it
    cd "$tree"
    if [ -f Cargo.toml ]; then
        mkdir -p .cargo
        build_env cargo vendor --locked vendor > .cargo/config.toml
        printf '\n[env]\nGIT_HASH = "%s"\n' "$tar_commit" >> .cargo/config.toml
    else
        echo "no Cargo.toml: nothing to vendor"
    fi
    cd "$tmp"
    tar -cJf "$orig" "$comp-$upstream"
    echo "vendored into $orig ($(du -h "$orig" | cut -f1))"
    ;;
crates)
    [ -f "$orig" ] || { echo "run '$0 fetch $comp' first" >&2; exit 1; }
    sgl_cargo=${SGL_CARGO:-$(command -v sgl-cargo || true)}
    [ -x "$sgl_cargo" ] || { echo "sgl-cargo is not installed (cargo install --path ~/work/small-gear-lab/sgl-cargo)" >&2; exit 1; }
    tmp=$(mktemp -d "$dl/crates.XXXXXX")
    trap 'rm -rf "$tmp"' EXIT
    tar -xJf "$orig" -C "$tmp"
    tree=$tmp/$comp-$upstream
    [ -f "$tree/Cargo.lock" ] || { echo "$comp: no Cargo.lock (not a Rust application): no crates"; exit 0; }
    # A patch of a vendored crate (debian/<comp>/vendor-patches/*.patch: cosmic-comp's protocol of cosmic-protocols) is applied to the vendor tree here, and the crate
    # becomes a package of its own, the variant named in vendor-patches/VARIANT (URL=NAME per line): the crate of the unpatched source stays as it is for the others.
    variants=()
    vp=("$here/debian/$comp"/vendor-patches/*.patch)
    if [ -e "${vp[0]}" ]; then
        for p in "${vp[@]}"; do
            patch -d "$tree" -p1 --no-backup-if-mismatch -s < "$p"
            # the checksum of every file that the patch changed, in the .cargo-checksum.json of its crate (cargo refuses a vendored file that does not match its checksum)
            python3 -I - "$tree/vendor" "$p" <<'PY'
import hashlib, json, re, sys
from pathlib import Path
vendor, patch = Path(sys.argv[1]), Path(sys.argv[2])
for crate, rel in re.findall(r"(?m)^\+\+\+ b/vendor/([^/]+)/(.+)$", patch.read_text()):
    if rel == ".cargo-checksum.json": continue
    ck = vendor / crate / ".cargo-checksum.json"
    d = json.loads(ck.read_text())
    d["files"][rel] = hashlib.sha256((vendor / crate / rel).read_bytes()).hexdigest()
    ck.write_text(json.dumps(d, separators=(",", ":")))
    print(f"checksum of vendor/{crate}/{rel} made again")
PY
        done
        while read -r v; do [ -n "$v" ] && variants+=(--variant-source "$v"); done < "$here/debian/$comp/vendor-patches/VARIANT"
    fi
    # what <codename>-crates has already is not made again (a crate of the same name and version is the same crate), only listed for the application
    SGL_REPREPRO_RELEASE=$codename sgl-reprepro list "$codename-crates" | awk '{print $2}' | sort -u > "$tmp/have"
    "$sgl_cargo" debs --app "$comp" --vendor "$tree/vendor" --lock "$tree/Cargo.lock" --config "$tree/.cargo/config.toml" --out "$tmp/out" --have "$tmp/have" "${variants[@]}"
    new=("$tmp"/out/crates/*.deb)
    if [ -e "${new[0]}" ]; then
        SGL_REPREPRO_RELEASE=$codename sgl-reprepro includedeb "$codename-crates" "${new[@]}"
    else
        echo "$comp: every crate is in $codename-crates already"
    fi
    mkdir -p "$cratesdir"
    cp "$tmp/out/apps/$comp/build-depends.txt" "$tmp/out/apps/$comp/cargo-config.toml" "$cratesdir/"
    echo "$comp: $(wc -l < "$cratesdir/build-depends.txt") crate packages in $codename-crates, listed in $cratesdir"
    ;;
diff)
    [ -f "$tarball" ] || { echo "run '$0 fetch $comp' first (the tarball is not there)" >&2; exit 1; }
    tmp=$(mktemp -d "$dl/diff.XXXXXX")
    trap 'rm -rf "$tmp"' EXIT
    mkdir -p "$tmp/upstream"
    # only the debian/ that upstream ships (the tarball has one top directory)
    tar -xzf "$tarball" -C "$tmp/upstream" --strip-components=1 --wildcards '*/debian/*' 2>/dev/null || true
    mkdir -p "$tmp/upstream/debian"
    # the exit status of diff only says that the two differ
    diff -ruN "$tmp/upstream/debian" "$here/debian/$comp" \
        | sed "s|$tmp/upstream/debian|upstream/debian|g; s|$here/debian/$comp|packaging/cosmic/debian/$comp|g" || true
    ;;
build)
    [ -f "$orig" ] || { echo "run '$0 fetch $comp' first" >&2; exit 1; }
    mkdir -p "$bd" "$out"
    cp -f "$orig" "$bd/"
    if [ "$noclean" = 1 ] && [ -d "$work/vendor" ]; then
        echo "--no-clean: reusing the work tree $work"
    else
        rm -rf "$work"
        tar -xJf "$orig" -C "$bd"
    fi
    rsync -a --delete "$here/debian/$comp/" "$work/debian/"
    # SGL_COSMIC_FLAGS: -fno-<feature> leaves out the patch whose header says `X-Sgl-Feature: <feature>` (see the top of this file)
    for flag in ${SGL_COSMIC_FLAGS:-}; do
        case "$flag" in
        -fno-*|-f*) ;;
        *) echo "SGL_COSMIC_FLAGS: $flag is not -f<feature> or -fno-<feature>" >&2; exit 1 ;;
        esac
        feature=${flag#-f}; feature=${feature#no-}
        patch=$(rg -l -- "^X-Sgl-Feature: $feature\$" "$work/debian/patches"/*.patch 2>/dev/null || true)
        if [ -z "$patch" ]; then
            echo "SGL_COSMIC_FLAGS: no patch of debian/$comp has the feature $feature" >&2
            exit 1
        fi
        case "$flag" in
        -fno-*)
            echo "SGL_COSMIC_FLAGS: $flag leaves out $(basename "$patch")"
            sed -i -- "\|^$(basename "$patch")\$|d" "$work/debian/patches/series"
            ;;
        esac
    done
    # The crates from packages (SGL_USE_CRATES=1 in the build containers, once `crates` has made the list): no vendor/, and the same path for the crates of every component
    use_crates=0
    if [ "${SGL_USE_CRATES:-0}" = 1 ] && [ -f "$cratesdir/cargo-config.toml" ] && [ "$noclean" != 1 ]; then
        use_crates=1
        sudo apt-get install -y --no-install-recommends $(sed 's/ (=.*//; s/,//' "$cratesdir/build-depends.txt")
        rm -rf "$work/vendor" "$work/.cargo"
        mkdir "$work/.cargo"
        cp "$cratesdir/cargo-config.toml" "$work/.cargo/config.toml"
        # A build.rs that writes below `target/` of its own crate directory (cosmic-files makes target/xdgen) writes in a directory of root here, /usr/share/cargo;
        # in the vendor/ tree it was ours. Those directories are made writable (in this container only: the image has them as the package has them).
        for rs in $(rg -l --glob build.rs -e 'from\("target' -e '"target/' /usr/share/cargo 2>/dev/null); do
            sudo install -d -o "$(id -u)" -g "$(id -g)" "$(dirname "$rs")/target"
        done
    fi
    # A crate of the tree whose build.rs does not say `rerun-if-changed` (cosmic-comp, cosmic-files, cosmic-notifications)
    # has the whole package directory as its input, debian/ included: a debian/ file newer than the last build, which
    # an edit of debian/control makes, would compile the crate again. Cargo only asks whether a file is *newer* than
    # the last build, so debian/ is given one old date, and an edit there is no reason to compile.
    find "$work/debian" -exec touch -h -d '2000-01-01 00:00:00 UTC' {} +
    cd "$work"
    # Kept target directory: the source is unpacked fresh every time (so that the source and the patches are what
    # they say), but the compiled crates stay in $dl/target/<component>, which the target directory of the tree links
    # to. Cargo tells a changed source file of a crate of the tree by its time, and a vendored crate by its version
    # only: a patch that changes a file of a vendored crate (our cosmic-protocols XML) must drop that crate's
    # compiled files, or the old ones are used without a word. Not CARGO_TARGET_DIR: the justfiles of cosmic-applets,
    # cosmic-settings and pop-launcher look in ./target for what they install.
    # With --no-clean the tree already has the target directory that it was built with.
    if [ "$noclean" != 1 ]; then
        cache=$dl/target/$comp
        # the compiled crates of every component that takes its crates from packages are in one directory (the same path for the sources: a crate is compiled once)
        [ "$use_crates" = 1 ] && cache=$dl/target/shared
        [ "$freshtarget" = 1 ] && rm -rf "$cache"
        mkdir -p "$cache"
        rm -rf "$work/target"
        ln -s "$cache" "$work/target"
        for dir in $(sed -nP 's|^\+\+\+ b/vendor/([^/]+)/.*|\1|p' "$here/debian/$comp"/patches/*.patch 2>/dev/null | sort -u); do
            spec=$dir
            # two versions of one crate are vendored as <name>-<version>: cargo wants name@version
            if [[ $dir =~ ^(.+)-([0-9]+\.[0-9]+\.[0-9]+.*)$ ]]; then spec=${BASH_REMATCH[1]}@${BASH_REMATCH[2]}; fi
            echo "a patch changes the vendored crate $dir: dropping its compiled files from $cache"
            build_env CARGO_HOME="$work/debian/cargo-home" CARGO_NET_OFFLINE=true \
                cargo clean --release --offline -p "$spec" \
                || { echo "could not drop $spec: dropping all of $cache" >&2; rm -rf "$cache"; mkdir -p "$cache"; }
        done
    fi
    # One profile for the components that take their crates from packages: the same lto, opt-level and panic make the same compiled crates, which are
    # shared (cargo gives a crate another hash for each of them). thin, opt-level 3 and unwind, because the components are modules of one desktop: a panic
    # ends the thread or the module and not the whole process. Not for what upstream makes fat (cosmic-comp, cosmic-screenshot, pop-launcher) and not
    # for cosmic-randr, whose dependencies are made small on purpose (a per-package setting that no variable of the environment changes).
    profile=()
    if [ "$use_crates" = 1 ]; then
        case "$comp" in
        cosmic-comp|cosmic-screenshot|pop-launcher|cosmic-randr) ;;
        *) profile=(CARGO_PROFILE_RELEASE_LTO=thin CARGO_PROFILE_RELEASE_OPT_LEVEL=3 CARGO_PROFILE_RELEASE_PANIC=unwind) ;;
        esac
    fi
    # -d: Build-Depends cannot see the toolchain of sgl-rust (not named in Build-Depends), so dpkg's dependency check is skipped.
    # -nc: no `clean` first (dh_clean deletes *.orig, which vendored crates list in their checksum files).
    build_env \
        CARGO_HOME="$work/debian/cargo-home" CARGO_NET_OFFLINE=true \
        ${profile[@]+"${profile[@]}"} \
        DEB_BUILD_OPTIONS="nocheck parallel=$(nproc)" \
        dpkg-buildpackage -us -uc -b -d -nc 2>&1 | tee "$dl/log-$comp-$full.txt"
    # only the debs of this version: the directory still has those of the versions built before
    cp -v "$bd"/*_"$full"_*.deb "$out"/
    for d in "$out"/*_"$full"_*.deb; do
        [ -f "$d" ] && dpkg-deb -f "$d" Package Version Depends | sed 's/^/  /'
    done
    echo "done: $out"
    ;;
*)
    echo "usage: $0 fetch|build|diff <component> [--no-clean | --fresh-target]" >&2
    exit 2
    ;;
esac
