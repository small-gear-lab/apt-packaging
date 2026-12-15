# The common part of the build.sh of a small Rust tool that is built from a tag of its GitHub repository (ripgsed, rbw, tree-sitter-cli).
# Source it from the build.sh of the directory, which sets (before the call) and then calls rust_tool_main "$@":
#   name             the source package (and the name of the directory below packaging/)
#   repo             owner/name on GitHub
#   tag_prefix       what comes before the version in the name of the tag ("v", or nothing)
#   ref_mode         (optional) "commit" when upstream has no tags: default_version is then a commit, the version is the one of debian/changelog
#   default_version  the version that is built when none is given
#   here             the directory of the build.sh
#   use_sgl_rust     (optional) 1 to build with the fixed toolchain of RUST_VERSION (package sgl-rust-<major.minor>, scripts/lib/rust.sh, which the build.sh sources itself:
#                    build-in-release.sh installs the package in the container when it finds that name in the build.sh). Without it, the cargo and rustc of Ubuntu (/usr/bin) are used
#                    and debian/control has them in Build-Depends.
#
#   build.sh fetch [version]   download the tag tarball, check it against the tag, then `cargo vendor` every crate (the one step that needs the network)
#   build.sh crates [version]  (on the host) make the packages sgl-crate-* of the crates of Cargo.lock, register those that <codename>-crates has not, list them for `build`
#   build.sh build [version] [--no-clean]
#                              dpkg-buildpackage on a fresh unpack. With the crates from packages (SGL_USE_CRATES=1 in the build containers, once `crates` has
#                              made the list): offline. Without: the crates come from crates.io as Cargo.lock says (--locked), the build needs the network.
#   build.sh [version]         the same as build
# The sources are in ~/.local/share/sgl-packaging/<codename>/<name>/orig/, the list of the crate packages next to it in crates/.
# The work tree is ~/.cache/<name>-dl/build/<name>-<version>/ (disposable); the deb lands in its parent.
. "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/gh-public.sh"

rust_tool_main() {
    local a noclean=0 args=() cmd=build
    for a in "$@"; do
        case "$a" in
            -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; return 0 ;;
            --no-clean) noclean=1 ;;
            *) args+=("$a") ;;
        esac
    done
    set -- ${args[@]+"${args[@]}"}
    case "${1:-}" in fetch|crates|build) cmd=$1; shift ;; esac
    # ref_mode=tag (the default): the argument is the version, the tag is <tag_prefix><version>.
    # ref_mode=commit (upstream has no tags): the argument is the commit; the version is the one in debian/changelog (<upstream>-<revision>)
    local ref_mode=${ref_mode:-tag}
    local version=${1:-$default_version} ver url upstream short
    if [ "$ref_mode" = commit ]; then
        upstream=$(sed -n "1s/^$name (\(.*\)-[^-]*).*/\1/p" "$here/debian/changelog")
        short=${upstream##*.}
        [ "${version#"$short"}" != "$version" ] || { echo "debian/changelog says commit $short, the commit asked for is $version" >&2; return 1; }
        ver=$upstream
        url=https://github.com/$repo/archive/$version.tar.gz
    else
        ver=$version
        url=https://github.com/$repo/archive/refs/tags/$tag_prefix$version.tar.gz
    fi
    local codename=${SGL_CODENAME:-$(. /etc/os-release && echo "$VERSION_CODENAME")}
    local cache=${XDG_CACHE_HOME:-$HOME/.cache}
    local root=$cache/$name-dl/build
    local work=$root/$name-$ver
    local origdir=${XDG_DATA_HOME:-$HOME/.local/share}/sgl-packaging/$codename/$name/orig
    local orig=$origdir/$name-$ver.tar.gz
    local vend=$origdir/$name-$ver-vendor.tar.xz
    local cratesdir
    cratesdir=$(dirname "$origdir")/crates

    if [ "$ref_mode" = tag ] && [ "$(sed -n "1s/^$name (\([0-9.]*\)-.*/\1/p" "$here/debian/changelog")" != "$version" ]; then
        echo "debian/changelog does not start with $name ($version-...)" >&2
        return 1
    fi
    mkdir -p "$cache/$name-dl"
    # cargo and rustc of Ubuntu (/usr/bin), not the rustup ones of the login shell
    local rustbin=""
    if [ "${use_sgl_rust:-0}" = 1 ]; then rustbin=$(sgl_rust_bin) || return 1; rustbin+=:; fi
    local -a clean_env=(env -i HOME="$HOME" LOGNAME="${LOGNAME:-$USER}" USER="${USER:-$LOGNAME}" LANG=C.UTF-8 TERM="${TERM:-dumb}" PATH="${rustbin}/usr/sbin:/usr/bin:/sbin:/bin")

    case "$cmd" in
    fetch)
        mkdir -p "$origdir"
        if [ -f "$orig" ] && [ -f "$vend" ] && [ "${REFETCH:-0}" != 1 ]; then
            echo "$orig and $vend are there (REFETCH=1 makes them again)"; return 0
        fi
        [ -f "$orig" ] || env -u LD_LIBRARY_PATH /usr/bin/curl -fsSL -o "$orig" "$url"
        # get-tar-commit-id stops reading after the header, so gzip gets SIGPIPE: not an error here.
        local embedded ref tagged
        embedded=$(set +o pipefail; gzip -dc "$orig" | git get-tar-commit-id)
        if [ "$ref_mode" = commit ]; then
            tagged=$version
        else
            ref=$(ghapi "repos/$repo/git/ref/tags/$tag_prefix$version" '.object.type + " " + .object.sha')
            if [ "${ref%% *}" = tag ]; then
                tagged=$(ghapi "repos/$repo/git/tags/${ref#* }" .object.sha)
            else
                tagged=${ref#* }
            fi
        fi
        [ "$embedded" = "$tagged" ] || { echo "source tarball commit $embedded != $tagged" >&2; return 1; }
        echo "source ok: $tagged"
        # every crate of Cargo.lock, so that `crates` has what it needs; --versioned-dirs: every directory gets its version (vendor/xml-0.8.10/)
        local tmp
        tmp=$(mktemp -d "$cache/$name-dl/vendor.XXXXXX")
        tar -xzf "$orig" -C "$tmp" --strip-components=1
        if ! grep -q '^source = ' "$tmp/Cargo.lock" 2>/dev/null; then
            # no crate from outside the project: nothing to vendor, and `crates` has nothing to make
            tar -cJf "$vend" --files-from /dev/null
            echo "$name: no crates from outside: nothing to vendor"
            rm -rf "$tmp"
            return 0
        fi
        ( cd "$tmp" && mkdir -p .cargo \
            && "${clean_env[@]}" cargo vendor --locked --versioned-dirs vendor > .cargo/config.toml \
            && tar --sort=name --owner=0 --group=0 --numeric-owner --mtime=@1700000000 -cJf "$vend" vendor .cargo \
            && echo "vendored $(find vendor -mindepth 1 -maxdepth 1 -type d | wc -l) crates into $vend ($(du -h "$vend" | cut -f1))" ) || { rm -rf "$tmp"; return 1; }
        rm -rf "$tmp"
        ;;
    crates)
        [ -f "$orig" ] && [ -f "$vend" ] || { echo "run '$0 fetch $version' first" >&2; return 1; }
        local sgl_cargo=${SGL_CARGO:-$(command -v sgl-cargo || true)}
        [ -x "$sgl_cargo" ] || { echo "sgl-cargo is not installed (cargo install --path ~/work/small-gear-lab/sgl-cargo)" >&2; return 1; }
        local tmp
        tmp=$(mktemp -d "$cache/$name-dl/crates.XXXXXX")
        tar -xzf "$orig" -C "$tmp" --strip-components=1
        tar -xJf "$vend" -C "$tmp"
        if [ ! -d "$tmp/vendor" ]; then echo "$name: no crates from outside: nothing to make"; rm -rf "$tmp"; return 0; fi
        # what <codename>-crates has already is not made again (a crate of the same name and version is the same crate), only listed for the tool
        SGL_REPREPRO_RELEASE=$codename sgl-reprepro list "$codename-crates" | awk '{print $2}' | sort -u > "$tmp/have"
        "$sgl_cargo" debs --app "$name" --vendor "$tmp/vendor" --lock "$tmp/Cargo.lock" --config "$tmp/.cargo/config.toml" --out "$tmp/out" --have "$tmp/have" || { rm -rf "$tmp"; return 1; }
        local -a new=("$tmp"/out/crates/*.deb)
        if [ -e "${new[0]}" ]; then
            SGL_REPREPRO_RELEASE=$codename sgl-reprepro includedeb "$codename-crates" "${new[@]}" || { rm -rf "$tmp"; return 1; }
        else
            echo "$name: every crate is in $codename-crates already"
        fi
        mkdir -p "$cratesdir"
        cp "$tmp/out/apps/$name/build-depends.txt" "$tmp/out/apps/$name/cargo-config.toml" "$cratesdir/"
        echo "$name: $(wc -l < "$cratesdir/build-depends.txt") crate packages in $codename-crates, listed in $cratesdir"
        rm -rf "$tmp"
        ;;
    build)
        mkdir -p "$root"
        # a build without `fetch` (the old way: crates from crates.io) takes the tag tarball itself
        if [ ! -f "$orig" ]; then
            mkdir -p "$origdir"
            env -u LD_LIBRARY_PATH /usr/bin/curl -fsSL -o "$orig" "$url"
        fi
        if [ "$noclean" = 0 ]; then rm -rf "$work"; fi
        if [ ! -d "$work" ]; then
            mkdir -p "$work"
            tar -xzf "$orig" -C "$work" --strip-components=1
        fi
        cp -f "$orig" "$root/${name}_$ver.orig.tar.gz"
        rm -rf "$work/debian"
        cp -a "$here/debian" "$work/debian"
        local -a offline=()
        if [ "${SGL_USE_CRATES:-0}" = 1 ] && [ -f "$cratesdir/cargo-config.toml" ]; then
            echo "== the crates are packages (offline)"
            sudo apt-get install -y --no-install-recommends $(sed 's/ (=.*//; s/,//' "$cratesdir/build-depends.txt")
            rm -rf "$work/vendor" "$work/.cargo"
            mkdir "$work/.cargo"
            cp "$cratesdir/cargo-config.toml" "$work/.cargo/config.toml"
            offline=(CARGO_NET_OFFLINE=true)
        else
            echo "== the crates come from crates.io (Cargo.lock, --locked)"
        fi
        cd "$work"
        echo "toolchain: $("${clean_env[@]}" rustc --version)"
        "${clean_env[@]}" ${offline[@]+"${offline[@]}"} \
            DEB_BUILD_OPTIONS="nocheck parallel=$(nproc)" \
            dpkg-buildpackage -us -uc -b -nc
        echo "debs are in $root"
        ;;
    esac
}
