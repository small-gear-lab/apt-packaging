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
# rustup, from the official installer, once, when the image is made: the toolchains are in /opt/rust (owned by the build user, so that rustup can
# add one, e.g. the nightly of a rust-toolchain.toml). The container's home is the host's per-release directory (a mount), so scripts/build-in-release.sh
# links ~/.cargo/bin and ~/.rustup to /opt/rust; the crates that cargo downloads stay in ~/.cargo/registry of that home, between builds.
# Only the build.sh scripts of cosmic, rustls-ffi and storytold-* use it (the others build with Ubuntu's rustc and cargo).
# Making the image again (--rebuild-image) brings the toolchain up to date.
RUN mkdir -p /opt/rust && chown ${UID}:${GID} /opt/rust
USER builder
RUN CARGO_HOME=/opt/rust/cargo RUSTUP_HOME=/opt/rust/rustup sh -c \
    'curl --proto "=https" --tlsv1.2 -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal --default-toolchain stable --no-modify-path'

