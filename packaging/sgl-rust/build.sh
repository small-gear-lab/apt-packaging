#!/bin/bash
# Build sgl-rust-<major.minor>: the official Rust toolchain of one release, as a package. Suite: stable (the files are the same whatever the Ubuntu release:
# they need only glibc 2.17 and libgcc_s).
#
# Usage: build.sh [--no-clean] [version]      (default: the version in RUST_VERSION at the top of this repository)
#
# Why a package of our own: Ubuntu has rustc-1.97 and no newer one, and COSMIC wants 1.95 or later. rustup is not used (a toolchain that moves when
# someone runs `rustup update` is not one that a build cache or a repository can rely on); this is the same files as rustup would install, fixed
# at one version, installed by apt, and used by the build scripts through RUST_VERSION.
#
# What it does: takes the manifest of the release (static.rust-lang.org/dist/channel-rust-<version>.toml), checks its signature against the Rust release key
# (the fingerprint is pinned below), downloads the components named in it (rustc, rust-std, cargo, rustfmt, clippy, rust-analyzer; the sources of the standard
# library in a second package, sgl-rust-src-<major.minor>), checks the sha256 of each against the manifest, and lays them out with the installer each of them carries
# in /usr/lib/sgl-rust/<major.minor>/. Nothing is put in /usr/bin: the build scripts name the directory (RUST_VERSION).
# The version in debian/changelog must be <version>-...; the debs end up in ~/.cache/sgl-rust-dl/out/.
set -euo pipefail
. "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../../scripts/lib/download.sh"
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done
here=$(cd "$(dirname "$0")" && pwd)
args=(); for a in "$@"; do [ "$a" = --no-clean ] || args+=("$a"); done
version=${args[0]:-$(tr -d '[:space:]' < "$here/../../RUST_VERSION")}
minor=${version%.*}
target=x86_64-unknown-linux-gnu
key_fpr=108F66205EAEB0AAA8DD5E1C85AB96E6FA1BE5FE   # Rust Language (Tag and Release Signing Key): public, rust-lang.org/policies/security (gitleaks:allow)

if [ "$(sed -n '1s/^sgl-rust-[0-9.]* (\([0-9.]*\)-.*/\1/p' "$here/debian/changelog")" != "$version" ]; then
    echo "debian/changelog does not start with sgl-rust-$minor ($version-...)" >&2; exit 1
fi
root=${XDG_CACHE_HOME:-$HOME/.cache}/sgl-rust-dl
dl=$root/dl
work=$root/work
rm -rf "$work" "$root/out"; mkdir -p "$dl" "$work" "$root/out"

# 1. the manifest, and its signature
base=https://static.rust-lang.org/dist
for f in channel-rust-$version.toml channel-rust-$version.toml.asc; do
    [ -f "$dl/$f" ] || sgl_download "$base/$f" "$dl/$f"
done
[ -f "$dl/rust-key.asc" ] || sgl_download https://static.rust-lang.org/rust-key.gpg.ascii "$dl/rust-key.asc"
gh=$(mktemp -d); trap 'rm -rf "$gh"' EXIT
GNUPGHOME=$gh gpg --batch --quiet --import "$dl/rust-key.asc" 2>/dev/null
got=$(GNUPGHOME=$gh gpg --batch --with-colons --fingerprint 2>/dev/null | awk -F: '/^fpr/{print $10; exit}')
[ "$got" = "$key_fpr" ] || { echo "the Rust release key is $got, not $key_fpr" >&2; exit 1; }
GNUPGHOME=$gh gpg --batch --verify "$dl/channel-rust-$version.toml.asc" "$dl/channel-rust-$version.toml" 2>&1 | sed -n '1,2p'
GNUPGHOME=$gh gpg --batch --status-fd 1 --verify "$dl/channel-rust-$version.toml.asc" "$dl/channel-rust-$version.toml" 2>/dev/null | grep -q '^\[GNUPG:\] GOODSIG' \
    || { echo "the signature of the manifest is not good" >&2; exit 1; }

# 2. the components of the manifest: name, file, sha256, one per line
python3 -I - "$dl/channel-rust-$version.toml" "$target" > "$work/components.tsv" <<'PY'
import sys, tomllib
m = tomllib.load(open(sys.argv[1], "rb")); t = sys.argv[2]
for n in ("rustc", "rust-std", "cargo", "rustfmt-preview", "clippy-preview", "rust-analyzer-preview", "rust-src"):
    p = m["pkg"][n]["target"]
    x = p.get(t) or p["*"]
    print(n, x["xz_url"], x["xz_hash"], sep="\t")
print("DATE", m["date"], "", sep="\t")
PY
date_=$(awk -F'\t' '$1=="DATE"{print $2}' "$work/components.tsv")
export SOURCE_DATE_EPOCH=$(date -u -d "$date_" +%s)

# 3. each component: download, check, install into the package tree
main=$work/main; src=$work/src
mkdir -p "$main" "$src"
prefix=/usr/lib/sgl-rust/$minor
while IFS=$'\t' read -r name url hash; do
    [ "$name" = DATE ] && continue
    file=$dl/$(basename "$url")
    [ -f "$file" ] || sgl_download "$url" "$file"
    echo "$hash  $file" | sha256sum -c - >&2 || { echo "wrong sha256: $file" >&2; exit 1; }
    ex=$work/x/$name; mkdir -p "$ex"; tar -xJf "$file" -C "$ex" --strip-components=1
    dest=$main; [ "$name" = rust-src ] && dest=$src
    ( cd "$ex" && ./install.sh --prefix="$prefix" --destdir="$dest" --disable-ldconfig >/dev/null )
    echo "installed $name"
done < "$work/components.tsv"
for d in "$main" "$src"; do
    rm -f "$d$prefix/lib/rustlib/uninstall.sh" "$d$prefix/lib/rustlib/install.log"
done
# every component's installer writes the same few files of lib/rustlib (components, rust-installer-version): they belong to the main package, and the package of
# the sources must not carry them too (dpkg refuses to unpack two packages that both have a file). It keeps lib/rustlib/src and its own manifest.
find "$src$prefix/lib/rustlib" -mindepth 1 -maxdepth 1 ! -name src ! -name 'manifest-rust-src' -exec rm -rf {} +

# the identity of the toolchain, for a cache of compiled crates: the whole of `rustc -vV` (version, commit, host, LLVM) and its sha256. A cache keys on this,
# not on the name of the package: 1.100.1 and 1.100.2 are not compatible, and neither are two builds of one version.
id=$("$main$prefix/bin/rustc" -vV)
{ printf 'sha256:%s\n' "$(printf '%s\n' "$id" | sha256sum | cut -d' ' -f1)"; printf '%s\n' "$id"; } > "$main$prefix/toolchain-id"

# 4. the two packages
mk() {   # mk <dir> <package> <arch> <depends> <summary> <text>
    local dir=$1 pkg=$2 arch=$3 deps=$4 summary=$5 text=$6
    mkdir -p "$dir/DEBIAN" "$dir/usr/share/doc/$pkg"
    cat > "$dir/DEBIAN/control" <<CONTROL
Package: $pkg
Source: sgl-rust-$minor
Version: $version-1~smallgearlab3
Architecture: $arch
Maintainer: small-gear-lab <289302950+marie-222@users.noreply.github.com>
Section: devel
Priority: optional
Homepage: https://www.rust-lang.org
${deps:+Depends: $deps
}Description: $summary
 $text
CONTROL
    gzip -9n -c "$here/debian/changelog" > "$dir/usr/share/doc/$pkg/changelog.gz"
    cat > "$dir/usr/share/doc/$pkg/copyright" <<'COPY'
Rust is licensed under MIT OR Apache-2.0; the files of the toolchain keep the notices they carry
(COPYRIGHT, LICENSE-APACHE, LICENSE-MIT, LICENSE-THIRD-PARTY in /usr/lib/sgl-rust/<version>/share/doc/). The toolchain is the one that
the Rust project publishes (static.rust-lang.org), unchanged.
COPY
    find "$dir" -type d -exec chmod 0755 {} +
    find "$dir" -exec touch -h -d "@$SOURCE_DATE_EPOCH" {} +
    dpkg-deb --root-owner-group -Zxz -z6 -b "$dir" "$root/out/${pkg}_$version-1~smallgearlab3_$arch.deb" >/dev/null
    echo "built $pkg"
}
# /usr/bin: alternatives, so that `cargo` and `rustc` are on every PATH while the toolchain stays in its own directory. The priority is the version (1.100 -> 1100):
# a later sgl-rust-1.101 (1101) takes over by itself. `|| true`: where Ubuntu's rustc or cargo owns the name as a plain file, the alternative is simply not made.
tools="cargo rustc rustdoc rustfmt cargo-fmt cargo-clippy clippy-driver rust-analyzer"
prio=$(printf '%d' "$(( ${minor%%.*} * 1000 + ${minor##*.} ))")
mkdir -p "$main/DEBIAN"
{
    echo '#!/bin/sh'
    echo 'set -e'
    echo 'if [ "$1" = configure ]; then'
    for t in $tools; do echo "    update-alternatives --install /usr/bin/$t $t $prefix/bin/$t $prio || true"; done
    echo 'fi'
    echo 'exit 0'
} > "$main/DEBIAN/postinst"
{
    echo '#!/bin/sh'
    echo 'set -e'
    echo 'if [ "$1" = remove ] || [ "$1" = deconfigure ]; then'
    for t in $tools; do echo "    update-alternatives --remove $t $prefix/bin/$t || true"; done
    echo 'fi'
    echo 'exit 0'
} > "$main/DEBIAN/prerm"
chmod 0755 "$main/DEBIAN/postinst" "$main/DEBIAN/prerm"
mk "$main" "sgl-rust-$minor" amd64 "libc6 (>= 2.17), libgcc-s1, gcc | c-compiler" \
   "the Rust toolchain $version (rustc, cargo, rustfmt, clippy, rust-analyzer)" \
   "The official Rust $version, fixed at one version and installed by apt in /usr/lib/sgl-rust/$minor/ (nothing in /usr/bin): rustc, rust-std for $target, cargo, rustfmt, clippy and rust-analyzer. The build scripts of the small-gear-lab repository use it through the file RUST_VERSION."
mk "$src" "sgl-rust-src-$minor" all "sgl-rust-$minor (>= $version)" \
   "the source of the Rust standard library $version" \
   "The sources of the standard library (rust-src), which rust-analyzer needs to show the code of std and core."
ls -1 "$root/out"
