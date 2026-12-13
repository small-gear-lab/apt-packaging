# sgl-rust: the Rust toolchain, fixed at one version

rustup is not used on this machine or in the build containers. The toolchain of every Rust build is **one version, from a package**: `sgl-rust-<major.minor>`
(`packaging/sgl-rust`, in `stable`), the version named in `RUST_VERSION` at the top of this repository (now `1.100.1`).

| Package | Version | What |
|---|---|---|
| `sgl-rust-1.100` | `1.100.1-1~smallgearlab3` | rustc, rust-std (x86_64-unknown-linux-gnu), cargo, rustfmt, clippy, rust-analyzer, in `/usr/lib/sgl-rust/1.100/` |
| `sgl-rust-src-1.100` | same | the sources of the standard library (`lib/rustlib/src`), which rust-analyzer needs |

- **Why not Ubuntu's `rustc-1.97`:** COSMIC asks for Rust 1.95 or later, but we follow upstream day by day, and a toolchain that a cache of compiled crates can rely on has to be one
  that moves when we move it, not when a point release lands. It is the Rust project's own binaries, repacked (an exception to "build from source": nothing here can bootstrap itself).
- **How it is made:** `packaging/sgl-rust/build.sh` takes the manifest of the release (`static.rust-lang.org/dist/channel-rust-<version>.toml`), checks its signature against the Rust release key
  (the fingerprint is pinned in the script) and the sha256 of every component against the manifest, and installs each with the installer it carries. The same bytes every time (`SOURCE_DATE_EPOCH` is
  the date of the release).
- **On the host:** `/usr/bin/cargo`, `rustc`, `rustdoc`, `rustfmt`, `cargo-fmt`, `cargo-clippy`, `clippy-driver` and `rust-analyzer` are alternatives (`update-alternatives`, priority 1100 for 1.100: a later
  `sgl-rust-1.101` takes over by itself). `~/.cargo/bin` has only what `cargo install` put there. The old rustup directory is in `~/.cache/rustup-removed-20261213/`.
- **In the build scripts:** `scripts/lib/rust.sh` (`sgl_rust_bin`: the directory, `sgl_rust_id`: the identity). `scripts/build-in-release.sh` installs the package in a build container (`cargo-c` and `cmake` too, where
  `cargo-cinstall` is used: rustls-ffi). `sgl-build-env-toolchain` holds the same on the host.
- **The identity of the toolchain** is `/usr/lib/sgl-rust/1.100/toolchain-id`: the sha256 and the whole text of `rustc -vV` (version, commit hash, host, LLVM). A cache of compiled crates keys on that, not on `1.100`:
  1.100.1 and 1.100.2 are not compatible.
- **Moving to another version:** change `RUST_VERSION`, the first entry of `packaging/sgl-rust/debian/changelog` and the package name (`sgl-rust-1.101`), build, register in `stable`, install; rebuild what depends on compiled artifacts.
