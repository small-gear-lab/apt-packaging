# The build environment of one Ubuntu release: ubuntu:<release> plus what the build.sh scripts of packaging/ need.
# Made and used by scripts/build-in-release.sh; do not run it by hand.
#
#   docker build --build-arg RELEASE=resolute --build-arg UID=$(id -u) --build-arg GID=$(id -g) \
#                -t sgl-build:resolute build-env
#
# The build user is the one of the host (same uid), with passwordless sudo: the container is thrown away after every
# build, and the scripts install their build dependencies with sudo apt-get, as they do on the host.
ARG RELEASE=resolute
FROM ubuntu:${RELEASE}
ARG UID=1000
ARG GID=1000
ENV DEBIAN_FRONTEND=noninteractive LANG=C.UTF-8
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
        build-essential devscripts debhelper dpkg-dev fakeroot quilt lintian \
        aria2 ca-certificates curl git gnupg jq ripgrep rsync sudo xz-utils zstd patch \
 && rm -rf /var/lib/apt/lists/*
# `apt-get source` (aria2, curl, openssl4, software-properties, ngtcp2: the packagings that start from Ubuntu's source package) needs deb-src
RUN for f in /etc/apt/sources.list.d/ubuntu.sources; do [ -f "$f" ] && sed -i 's/^Types: deb$/Types: deb deb-src/' "$f"; done
# ubuntu images have a user "ubuntu" with uid 1000: replace it by the host's
RUN (userdel -r ubuntu 2>/dev/null || true) \
 && (getent group ${GID} >/dev/null || groupadd -g ${GID} builder) \
 && useradd -m -u ${UID} -g ${GID} -s /bin/bash builder \
 && echo 'builder ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/builder \
 && chmod 0440 /etc/sudoers.d/builder
# No Rust toolchain here. The build.sh scripts that need one (cosmic, rustls-ffi, storytold-*) use the package sgl-rust-<major.minor> of RUST_VERSION, which
# scripts/build-in-release.sh installs from our `stable` repository when the container starts (packaging/sgl-rust): one version, a package, the same on the host.
# The crates that cargo downloads stay in ~/.cargo/registry of the per-release home, between builds.
USER builder

