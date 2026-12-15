#!/bin/bash
# Build the php-include-lsp deb from a tag of https://github.com/small-gear-lab/php-include-lsp. Suite: resolute (the release is in the version: 26.04.N).
#
#   build.sh fetch [version]     download the tag tarball, check it against the tag, then `cargo vendor` every crate (needs the network)
#   build.sh crates [version]    (on the host) make the packages sgl-crate-* of the crates of Cargo.lock, register those that <codename>-crates has not, list them for `build`
#   build.sh build [version] [--no-clean]
#                                dpkg-buildpackage with the debian/ of this directory, in a fresh unpack. With the crates from packages
#                                (SGL_USE_CRATES=1 in the build containers, once `crates` has made the list) it is offline; without, the crates
#                                come from crates.io as Cargo.lock says (--locked)
#   build.sh [version]           the same as build
#
# The default version is 0.3.0: the version in debian/changelog must be <version>-...; bump the ~smallgearlab number there.
# The Rust is the fixed toolchain of RUST_VERSION (package sgl-rust-<major.minor>, scripts/lib/rust.sh), not Ubuntu's. Common part: scripts/lib/rust-tool.sh.
# One deb with the six programs of the workspace in /usr/bin (php-include-lsp starts the daemon and the MCP servers that sit next to it).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
name=php-include-lsp
repo=small-gear-lab/php-include-lsp
tag_prefix=v
default_version=0.3.0
. "$here/../../scripts/lib/rust.sh"
use_sgl_rust=1
. "$here/../../scripts/lib/rust-tool.sh"
rust_tool_main "$@"
