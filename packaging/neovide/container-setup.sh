#!/bin/bash
# Run by scripts/build-in-release.sh in the build container, before the build: what build-patched.sh needs (the build of Neovide from source:
# a C/C++ compiler and CMake for skia's glue, the development files of the libraries that winit and skia link, jq and curl for gh-public.sh).
# The packaging of neovide has no debian/control: this list is its Build-Depends.
set -euo pipefail
sudo apt-get update -qq
sudo apt-get install -y --no-install-recommends \
    build-essential cmake pkg-config git curl jq ca-certificates python3 clang libclang-dev \
    libssl-dev libfreetype-dev libfontconfig-dev libexpat1-dev libbz2-dev libasound2-dev \
    libxcursor-dev libxi-dev libx11-dev libxcb1-dev libxkbcommon-dev libxkbcommon-x11-dev libwayland-dev libegl-dev libgl-dev
