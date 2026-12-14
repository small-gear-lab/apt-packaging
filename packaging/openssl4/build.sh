#!/bin/bash
# Rebuild libssl4 (OpenSSL 4, runtime libraries only) from Ubuntu's openssl source for stonking, on resolute.
#
#   build.sh fetch [version]   download Ubuntu's source package (orig tarball + signature) into
#                              ~/.cache/openssl4-dl/orig/ and verify the tarball against OpenSSL's release key
#                              (debian/upstream/signing-key.asc, throw-away GNUPGHOME)
#   build.sh build [version] [--no-clean]
#                              unpack the tarball afresh (or, with --no-clean, keep the work tree of the last
#                              build), copy debian/ into it and build libssl4
#
# <version> is the upstream version (default 4.0.3); the Ubuntu revision is the one in debian/changelog.
# debian/ in this directory is the source of truth; the work tree is thrown away on every build.
# The deb ends up in ~/.cache/openssl4-dl/deb/build/. Add it with:
#   sgl-reprepro includedeb resolute ~/.cache/openssl4-dl/deb/build/libssl4_*.deb
# (see ~/.local/share/apt/docs/openssl4-build.md)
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
version=${2:-4.0.3}
ubuntu_rev=1ubuntu1
dl=${XDG_CACHE_HOME:-$HOME/.cache}/openssl4-dl
origdir=${XDG_DATA_HOME:-$HOME/.local/share}/sgl-packaging/$(. /etc/os-release && echo "$VERSION_CODENAME")/openssl4/orig   # the sources the debs are built from: not a cache
orig=$origdir/openssl_$version.orig.tar.gz
bd=$dl/deb/build
work=$bd/openssl-$version

case "$cmd" in
fetch)
    mkdir -p "$origdir" "$dl"
    cd "$origdir"
    # pull-lp-source verifies the .dsc and the files against Launchpad's checksums.
    if [ ! -f "$orig" ] || [ ! -f "$orig.asc" ]; then
        if ! pull-lp-source --download-only openssl "$version-$ubuntu_rev"; then
            # Ubuntu does not have this version yet (4.1.0 was upstream-only when we first built it): take the
            # release tarball and its signature from the OpenSSL GitHub release, and check the tarball against
            # the sha256 digest GitHub reports for the asset as well as the signature below.
            echo "Ubuntu has no openssl $version-$ubuntu_rev; using the upstream release" >&2
            base=https://github.com/openssl/openssl/releases/download/openssl-$version
            env -u LD_LIBRARY_PATH curl -fsSL -o "$orig" "$base/openssl-$version.tar.gz"
            env -u LD_LIBRARY_PATH curl -fsSL -o "$orig.asc" "$base/openssl-$version.tar.gz.asc"
            want=$(env -u LD_LIBRARY_PATH curl -fsSL "https://api.github.com/repos/openssl/openssl/releases/tags/openssl-$version" \
                | jq -r ".assets[] | select(.name==\"openssl-$version.tar.gz\") | .digest")
            [ "$want" = "sha256:$(sha256sum "$orig" | cut -d' ' -f1)" ] \
                || { echo "digest of the tarball differs from the one on the release page ($want)" >&2; exit 1; }
        fi
    fi
    gh=$(mktemp -d "$dl/gnupg.XXXXXX")
    trap 'rm -rf "$gh"' EXIT
    chmod 700 "$gh"
    GNUPGHOME=$gh gpg --quiet --import "$here/debian/upstream/signing-key.asc"
    out=$(GNUPGHOME=$gh gpg --status-fd 1 --verify "$orig.asc" "$orig" 2>&1)
    grep -q '^\[GNUPG:\] GOODSIG ' <<<"$out" && grep -q '^\[GNUPG:\] VALIDSIG ' <<<"$out" \
        || { echo "signature check failed:" >&2; echo "$out" >&2; exit 1; }
    echo "verified $(basename "$orig")"
    grep '^\[GNUPG:\] VALIDSIG ' <<<"$out" | cut -d' ' -f3
    ;;
build)
    [ -f "$orig" ] && [ -f "$orig.asc" ] || { echo "run '$0 fetch $version' first" >&2; exit 1; }
    mkdir -p "$bd"
    cp -f "$orig" "$bd/openssl_$version.orig.tar.gz"
    cp -f "$orig.asc" "$bd/openssl_$version.orig.tar.gz.asc"
    if [ "$noclean" = 1 ] && [ -d "$work" ]; then
        echo "--no-clean: reusing the work tree $work"
    else
        rm -rf "$work"
        tar -xzf "$bd/openssl_$version.orig.tar.gz" -C "$bd"
    fi
    rsync -a --delete "$here/debian/" "$work/debian/"
    cd "$work"
    # Start from an empty environment, like a real builder: the login shell exports LD_RUN_PATH
    # (ld turns it into RUNPATH), LD_LIBRARY_PATH, LIBRARY_PATH and PKG_CONFIG_PATH, and /usr/local must not leak in.
    # nocheck: the test suite takes long; the checks that matter are made on the built deb (see the notes).
    env -i \
        HOME="$HOME" LOGNAME="${LOGNAME:-$USER}" USER="${USER:-$LOGNAME}" LANG=C.UTF-8 TERM="${TERM:-dumb}" \
        PATH=/usr/sbin:/usr/bin:/sbin:/bin \
        PKG_CONFIG_LIBDIR=/usr/lib/x86_64-linux-gnu/pkgconfig:/usr/lib/pkgconfig:/usr/share/pkgconfig \
        DEB_BUILD_OPTIONS="nocheck parallel=$(nproc)" \
        dpkg-buildpackage -us -uc -b ${nc[@]+"${nc[@]}"}
    echo "debs are in $bd"
    ;;
*)
    echo "usage: $0 fetch|build [version] [--no-clean]" >&2
    exit 2
    ;;
esac
