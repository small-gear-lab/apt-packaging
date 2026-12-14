#!/bin/bash
# Build the sgl-apt-serve deb from a tag of https://github.com/small-gear-lab/apt-serve. Suite: resolute (the release is in the version: 26.04.N).
#
#   build.sh fetch [version]     download the tag tarball, check it against the tag (it has no crates from outside: nothing is vendored)
#   build.sh crates [version]    nothing to make (the project has no dependencies); there for release-plan
#   build.sh build [version] [--no-clean]
#                                dpkg-buildpackage with the debian/ of this directory, in a fresh unpack
#   build.sh [version]           the same as build
#
# The default version is 0.1.0: the version in debian/changelog must be <version>-...; bump the ~smallgearlab number there.
# The Rust is the one of Ubuntu (cargo and rustc from /usr/bin). Common part: scripts/lib/rust-tool.sh.
# The deb has the program and the template unit sgl-apt-serve@.service (instance = the user whose repositories are served); nothing is enabled or
# started by the installation (system/README.md).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
name=sgl-apt-serve
repo=small-gear-lab/apt-serve
tag_prefix=v
default_version=0.1.0
. "$here/../../scripts/lib/rust-tool.sh"
rust_tool_main "$@"
