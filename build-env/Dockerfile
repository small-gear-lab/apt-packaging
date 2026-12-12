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
        ca-certificates curl git gnupg jq ripgrep rsync sudo xz-utils zstd patch \
 && rm -rf /var/lib/apt/lists/*
# ubuntu images have a user "ubuntu" with uid 1000: replace it by the host's
RUN (userdel -r ubuntu 2>/dev/null || true) \
 && (getent group ${GID} >/dev/null || groupadd -g ${GID} builder) \
 && useradd -m -u ${UID} -g ${GID} -s /bin/bash builder \
 && echo 'builder ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/builder \
 && chmod 0440 /etc/sudoers.d/builder
USER builder
