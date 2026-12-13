#!/bin/bash
# Run as root-by-sudo in the build container before the build dependencies of mozc are installed (scripts/build-in-release.sh):
# mozc is built with Bazel, which is not in Ubuntu, and the build.sh makes a Python venv (jaconv) for the UT dictionaries.
# Bazel comes from Google's apt repository, as on the host (/etc/apt/sources.list.d/bazel.sources); its signing key is
# bazel-archive-keyring.asc here, the keyring of the host, and it is used only if it carries the known fingerprint.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
want=71A1D0EFCFEB6281FD0437C93D5919B448457EE0
have=$(gpg --show-keys --with-colons "$here/bazel-archive-keyring.asc" | awk -F: '/^fpr/ { print $10 }')
case " $have " in *"$want"*) ;; *) echo "bazel-archive-keyring.asc does not carry $want" >&2; exit 1 ;; esac
sudo sh -c "gpg --dearmor < '$here/bazel-archive-keyring.asc' > /usr/share/keyrings/bazel-archive-keyring.gpg"
sudo tee /etc/apt/sources.list.d/bazel.sources >/dev/null <<'SRC'
Types: deb
URIs: https://storage.googleapis.com/bazel-apt/
Suites: stable
Components: jdk1.8
Signed-By: /usr/share/keyrings/bazel-archive-keyring.gpg
Architectures: amd64
SRC
sudo apt-get update -qq
sudo apt-get install -y bazel python3-venv python3-pip
