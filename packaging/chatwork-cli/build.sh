#!/bin/bash
# Build the chatwork-cli deb from a commit of https://github.com/small-gear-lab/chatwork-cli. Suite: resolute.
#
#   build.sh fetch [commit]      download the GitHub archive of the commit, check it (the commit id embedded in the tarball must be the one asked for), then `cargo vendor` every crate (needs the network)
#   build.sh crates [commit]     (on the host) make the packages sgl-crate-* of the crates of Cargo.lock, register those that <codename>-crates has not, list them for `build`
#   build.sh build [commit] [--no-clean]
#                                dpkg-buildpackage with the debian/ of this directory, in a fresh unpack. With the crates from packages
#                                (SGL_USE_CRATES=1 in the build containers, once `crates` has made the list) it is offline; without, the crates
#                                come from crates.io as Cargo.lock says (--locked)
#   build.sh [commit]            the same as build
#
# Upstream has no tags yet: the version is Cargo.toml's plus the date of the snapshot and the short commit id (the date has to grow with every
# new snapshot, because the short id does not sort). The version in debian/changelog must be <Cargo.toml's>+git<date>.<short commit>-1~...;
# bump the ~smallgearlab number there. The Rust is the one of Ubuntu (cargo and rustc from /usr/bin). Common part: scripts/lib/rust-tool.sh.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
name=chatwork-cli
repo=small-gear-lab/chatwork-cli
ref_mode=commit
default_version=3c34d8e41458526ed2fbf85802981abf578abafd
. "$here/../../scripts/lib/rust-tool.sh"
rust_tool_main "$@"
