# The Rust toolchain of the build scripts: the one version of RUST_VERSION (top of this repository), installed by the package sgl-rust-<major.minor>
# (packaging/sgl-rust) in /usr/lib/sgl-rust/<major.minor>/. rustup is not used.
#
#   . scripts/lib/rust.sh
#   sgl_rust_bin     the directory with rustc and cargo (prints it; fails when the package is not installed)
#   sgl_rust_id      the identity of that toolchain: the first line of its toolchain-id file, sha256:<hash of `rustc -vV`>
#
# A cache of compiled crates keys on sgl_rust_id, not on the version: 1.100.1 and 1.100.2 are not compatible.

sgl_rust_version() {
    tr -d '[:space:]' < "$(dirname "${BASH_SOURCE[0]}")/../../RUST_VERSION"
}

sgl_rust_bin() {
    local v minor dir
    v=$(sgl_rust_version)
    minor=${v%.*}
    dir=/usr/lib/sgl-rust/$minor/bin
    if [ ! -x "$dir/cargo" ]; then
        echo "the Rust toolchain $v is not installed (apt-get install sgl-rust-$minor): no $dir/cargo" >&2
        return 1
    fi
    printf '%s\n' "$dir"
}

sgl_rust_id() {
    local v minor
    v=$(sgl_rust_version)
    minor=${v%.*}
    sed -n '1p' "/usr/lib/sgl-rust/$minor/toolchain-id"
}
