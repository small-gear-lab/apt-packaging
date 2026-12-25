# small-gear-lab apt

A personal apt repository for one Ubuntu 26.10 (`stonking`, amd64) machine, and the recipes that build
its packages. The repository of 26.04 (`resolute`) is frozen (`docs/README.md`, "Frozen releases"). It is a record of how that machine is set up, kept so that the setup can be rebuilt; it is
not a general-purpose tool.

| Where | What |
|---|---|
| `docs/` | how the repository works, and one build note per package family (`kitty-build.md`, `curl-build.md`, `rustls-build.md`, `mozc-build.md`, `neovim-build.md`, `neovide-patched.md`, `aria2-build.md`, `photocraft-build.md`, `v4l2loopback-build.md`, `onedrive-build.md`, `chatwork-cli-build.md`, `mcp-language-server-build.md`, `php-include-lsp-build.md`, `gitleaks-build.md`, `libinput-gestures-build.md`, `golang-build.md`, `ninja-build.md`, `rbw-build.md`, `ripgsed-build.md`, `taskforce-build.md`, `gyazo-mcp-server-build.md`, `ios-webkit-debug-proxy-build.md`, `rclone-build.md`, `usbmuxd-build.md`, `sgl-compat-names.md`, `sgl-clamav-scan.md`, `mainline-build.md`, `git-build.md`, `ffmpeg-build.md`, `obs-studio-build.md`, `sgl-workstation.md`, `vendor-debs.md`, `fcitx5-build.md`) |
| `packaging/` | one directory per package: `build.sh` and the `debian/` tree it builds from |
| `pubkeys/` | the public key that signs the repository |
| `repos/small-gear-lab/<codename>/conf/` | reprepro's configuration of one Ubuntu release, `resolute` today (the generated `db/`, `dists/` and `pool/` are not kept) |
| `system/` | the files that live outside this tree (scripts, apt and gpg-agent settings) and how to install them |
| `scripts/` | `check-publishable.sh`: looks for secrets and private details before anything is published |

Packages built here:

- `kitty` 0.51.0 with a few IME patches and a local status-symbol option, and the `kitty-slang-compiler` it needs to
  build; `fonts-sgl-status-icons` is the font that option uses
- `curl` 8.24.0 (the security release of 2026-12-09) with HTTP/3 (ngtcp2 + nghttp3), in two flavours: `curl-openssl` on top of Ubuntu's OpenSSL 3.5, and
  `curl-rustls` with Rustls (Encrypted Client Hello, `--capath` and `--pinnedpubkey`). `curl` and `libcurl4t64`
  are metapackages that pick one of them.
- `rustls-ffi-quic` (`librustls-quic`): rustls-ffi with a C API over `rustls::quic`, from
  <https://github.com/small-gear-lab/rustls-ffi-quic>, and `ngtcp2-crypto-rustls`, the ngtcp2 helper that uses
  it. Both are what the Rustls flavour of curl needs for HTTP/3.
- `rustls-ffi` 0.15.8 as upstream has it (not used by the packages above)
- `mozc` 3.35.6354 with the UT dictionaries merged into the system dictionary (`mozc-server`, `mozc-data`,
  `mozc-utils-gui`, `fcitx5-mozc`, `fcitx-mozc-data`, `ibus-mozc`, `emacs-mozc`, `emacs-mozc-bin`), built with Bazel from
  the `debian/` of phoepsilonix/mozc-deb; no fcitx4 package. Ubuntu has 2.29 without UT dictionaries
- `neovim` and `neovim-runtime` 0.13.0: Ubuntu's 0.11.6 packaging carried over to the newer upstream release, built
  without the test suite and with the tree-sitter grammars that upstream pins (Ubuntu's `tree-sitter-*-src`
  packages are older than what the 0.12 runtime queries expect)
- `neovide`: 0.17.7, built from source with a patch series, in `stonking` and in `resolute` (see `docs/neovide-patched.md`). The repack of the
  official release binary, checked against the sha256 digest GitHub reports for the asset, is the fallback (`build-official.sh`)
- `tree-sitter-cli` 0.27.2: built from the tag with Ubuntu's Rust (the default features: the official binary also has wasm). It has
  Ubuntu's package name with a newer version, because nvim-treesitter needs 0.26.1 or later to build parsers
- `aria2` 1.37.0 with SOCKS5 proxy support (Ubuntu's packaging plus one patch)
- `software-properties-common` and `python3-software-properties` 0.120.2 (Ubuntu's packaging, with the packagekit
  dependencies of `software-properties-common` removed: it does not use PackageKit; `add-apt-repository` works without it).
  `packagekit` and `gir1.2-packagekitglib-1.0` are pinned to -1 in `system/apt/preferences.d/small-gear-lab`
- `evdi` 1.15.1-197 (Synaptics' DisplayLink package, repacked with one patch to the DKMS source): the cursor plane of a
  DisplayLink output is sent as rectangles to cosmic-comp too, and the place of a cursor that goes away is sent
  (`docs/evdi-cursor.md`). It is in `stable`: DKMS builds the module where it is installed, so the deb is the same for every release.
- `obs-backgroundremoval` 1.4.1: the OBS Studio plugin that removes the background of a video source, built from the tag of
  royshil/obs-backgroundremoval against the system's OpenCV and ONNX Runtime and the libobs of the OBS Project's
  `obs-studio` (upstream has no `debian/`, and its .deb files depend on Ubuntu's libobs, which excludes that `obs-studio`)
- `v4l2loopback-dkms` 0.15.4: the DKMS source of the virtual camera module, from the upstream release (Ubuntu has 0.15.3), with
  the two files that load it at boot as `/dev/video10` ("Virtual Camera"; `docs/v4l2loopback-build.md`)
- `fcitx5` 5.1.25, `fcitx5-qt` 5.1.17, `fcitx5-gtk` 5.1.8 and `fcitx5-configtool` 5.1.18: Debian sid's packaging, built for
  Ubuntu 26.04 (the PPA of ikuya-fruitsbasket did the same, but late), without the GTK2 IM module and without KDE (no
  `kde-config-fcitx5`, no Plasma libraries). Ubuntu has older ones (`docs/fcitx5-build.md`)
- `onedrive` 2.5.12: abraunegg/onedrive on Ubuntu's 2.5.10 packaging (the same three patches, refreshed), so that the client
  is a package with the system's libcurl instead of a copy built by hand (`docs/onedrive-build.md`)
- `chatwork-cli` (snapshot 0.1.0+git): the Chatwork command line client of small-gear-lab/chatwork-cli, built with Ubuntu's Rust and
  the crates of its Cargo.lock; `chatwork` and `cw` (`docs/chatwork-cli-build.md`)
- `oxihead` (snapshot 0.1.0+git): our proxy that rewrites HTTP request headers per domain (HTTP/1.1, HTTP/2 and HTTP/3; a PAC file for browsers; a CA limited
  by name constraints), built with Ubuntu's Rust and the crates of its Cargo.lock; `/usr/bin/oxihead`, a systemd user unit, and the system unit of its transparent
  mode (a user of its own, an nftables redirect of TCP 443; nothing is enabled or started by the installation; `docs/oxihead-build.md`)
- `php-include-lsp` 0.2.0: our own include-aware front-end for Intelephense, with the daemon, the MCP servers and the analysis of script tags (`js-tags-scan`, `js-lsp-proxy`), built from the tag
  with Ubuntu's Rust (six programs in `/usr/bin`; `docs/php-include-lsp-build.md`)
- `mcp-language-server` 0.1.1: isaacphi's MCP server for language servers, built from the tag with Ubuntu's Go (static binary;
  `docs/mcp-language-server-build.md`)
- `sgl-workstation`: a metapackage (no files) whose Depends and Recommends are what this machine is set up with, so that the list to
  carry over to a new release is one file (`docs/sgl-workstation.md`)
- `discord`, `obsidian`, `cloudflare-warp`: the vendors' `.deb` files, fetched from the vendors by their recipes and registered unchanged (in `stable`,
  with the vendor's version; `docs/vendor-debs.md`)
- `gitleaks` 8.30.1: the secret scanner, built from the tag with Ubuntu's Go (a static binary that prints its version; Ubuntu's does not;
  `docs/gitleaks-build.md`)
- `libinput-gestures` 2.81: touchpad gestures (scripts only, so in `stable`), from upstream's tag instead of a package made by hand
  (`docs/libinput-gestures-build.md`)
- `golang-1.27-go` and the rest of the Go toolchain 1.27.5, and `golang-go` and the others at `2:1.27~1`: Debian's source package of the
  latest Go (Ubuntu 26.04 has 1.26) and Ubuntu stonking's `golang-defaults`, rebuilt for 26.04 (`docs/golang-build.md`)
- `sgl-compat-names`: the names `bat` and `fd` (links) for Ubuntu's `bat` and `fd-find`, which install `batcat` and `fdfind` (`docs/sgl-compat-names.md`)
- `rclone`: built from the tag (static, no cgo), in place of the binary that upstream's install script put into `/usr/bin` (`docs/rclone-build.md`)
- `usbmuxd`: a pinned snapshot of upstream's master (89 commits after the 2020 release that Ubuntu ships), through `scripts/lib/git-snapshot.sh` (`docs/usbmuxd-build.md`)
- `sgl-clamav-scan`: the weekly and dependency-cache ClamAV scans and their timers, with the Chatwork report (`docs/sgl-clamav-scan.md`)
- `ffmpeg` 9.1 (with libfdk-aac, libvvenc, libvmaf, libklvanc) and its libraries, and `obs-studio` 33.0.3 (browser source, AJA): built from the upstream sources with the packaging
  of the ubuntuhandbook1 and OBS PPAs, which they replace (`docs/ffmpeg-build.md`, `docs/obs-studio-build.md`)
- `git` 2.98.0 (all its packages) and `mainline` 1.4.15: built from the tags, replacing the packages of the `git-core` and `cappelikan` PPAs (`docs/git-build.md`,
  `docs/mainline-build.md`)
- `rbw` 1.15.0: the Bitwarden command line client, built from the tag (the signing of this repository uses it, and it has to follow the
  Bitwarden API; `docs/rbw-build.md`)
- `ninja-build` 1.13.2: upstream's tag built with CMake and Ninja (Release), same version as Ubuntu's so with `+smallgearlab` in the version
  (`docs/ninja-build.md`)
- `gemini-api-cli` 0.7.0: google-gemini's Gemini API client, built from the tag with the Go of this repository (the module asks for Go 1.26.10;
  Ubuntu has 1.26.8), a static binary that carries its version and build time (`docs/golang-build.md`)
- `pollo-cli` 0.14.0: repack of the official Pollo AI CLI (`pollo`, from the npm package `@pollo-ai/cli-linux-x64`), checked
  against the registry's sha512 integrity and its ECDSA signature. Upstream calls it a preview, so it was in `resolute-testing` until it was promoted (2026-12-13). It is in `stable` since 2026-12-14: a static binary, the same deb for every release
- fonts: `fonts-shippori-mincho`, `storytold-craft-fonts` (a metapackage) and `fonts-sgl-status-icons`
- `storytold-photocraft` and `photocraft-cli`: the PhotoCraft image editor and its CLI, built from the upstream tag
- `storytold-vectorcraft` and `vectorcraft-cli`: the VectorCraft vector illustration editor and its CLI, built the same
  way and split the same way
- `storytold-filmcraft` and `storytold-effectcraft` (each with a `-cli` package): the FilmCraft video editor and the
  EffectCraft motion graphics compositor, built the same way and split the same way. EffectCraft is built from a
  snapshot of a `cargo fetch` CARGO_HOME, because `cargo vendor` cannot handle its lock. 
Start with `docs/README.md`.

Before publishing, run `scripts/check-publishable.sh` (needs `gitleaks` and `ripgrep`). It scans the tree and
the history, and checks the commit addresses. The strings it must not find are listed in a local file kept out
of the repository; `scripts/check-publishable.patterns.example` shows the format.

## License

The scripts, notes and configuration written for this repository are licensed under either of

- Apache License, Version 2.0 ([LICENSE-APACHE](LICENSE-APACHE))
- MIT license ([LICENSE-MIT](LICENSE-MIT))

at your option. See [NOTICE](NOTICE) for the attribution and for the third-party files below.

This does **not** cover the third-party material in `packaging/*/debian/`. Those trees start from
Ubuntu's and Debian's packaging and keep their own licenses: read `debian/copyright` and the headers of
the files in `debian/patches/`. The two IME patches written here for kitty (`0016`, `0017`) change kitty's
own source and have no header of their own; treat them as covered by kitty's license, GPL-3.0-only.
`0015` only adapts a Debian patch (one line of `go.mod`).
