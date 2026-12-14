#!/bin/bash
# Build the tree-sitter-cli deb from a tag of https://github.com/tree-sitter/tree-sitter. Suite: resolute.
#
#   build.sh fetch [version]     download the tag tarball, check it against the tag, then `cargo vendor` every crate (needs the network)
#   build.sh crates [version]    (on the host) make the packages sgl-crate-* of the crates of Cargo.lock, register those that <codename>-crates has not, list them for `build`
#   build.sh build [version] [--no-clean]
#                                dpkg-buildpackage with the debian/ of this directory, in a fresh unpack. With the crates from packages
#                                (SGL_USE_CRATES=1 in the build containers, once `crates` has made the list) it is offline; without, the crates
#                                come from crates.io as Cargo.lock says (--locked)
#   build.sh [version]           the same as build
#
# The default version is 0.27.2: the version in debian/changelog must be <version>-...; bump the ~smallgearlab number there.
# The Rust is the one of Ubuntu (cargo and rustc from /usr/bin, not the rustup one of the login shell). Common part: scripts/lib/rust-tool.sh.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
name=tree-sitter-cli
repo=tree-sitter/tree-sitter
tag_prefix=v
default_version=0.27.2
. "$here/../../scripts/lib/rust-tool.sh"
rust_tool_main "$@"
