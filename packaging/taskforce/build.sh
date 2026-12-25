#!/bin/bash
# Build the taskforce deb from a tag of https://github.com/small-gear-lab/taskforce. Suite: stonking.
#
#   build.sh fetch [version]      download the tag tarball, check it against the tag, then `cargo vendor` every crate (needs the network)
#   build.sh crates [version]     (on the host) make the packages sgl-crate-* of the crates of Cargo.lock, register those that <codename>-crates has not, list them for `build`
#   build.sh build [version] [--no-clean]
#                                 dpkg-buildpackage with the debian/ of this directory, in a fresh unpack
#   build.sh [version]            the same as build
#
# The commit of the tag is also in debian/rules (the tarball has no .git, and `taskforce --version` names the commit): change both.
# The Rust is the one of Ubuntu (cargo and rustc from /usr/bin). Common part: scripts/lib/rust-tool.sh.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
name=taskforce
repo=small-gear-lab/taskforce
tag_prefix=v
default_version=0.6.0
. "$here/../../scripts/lib/rust-tool.sh"
rust_tool_main "$@"
