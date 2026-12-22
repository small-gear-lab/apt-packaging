# php-include-lsp packaging

`php-include-lsp` of https://github.com/small-gear-lab/php-include-lsp (Rust, MIT OR Apache-2.0): a front-end for Intelephense that understands `include` / `require`
(a resident daemon keeps the reverse include index of a repository), MCP servers for that index and for an LSP server, and the analysis of the `<script>` / `<link>`
tags of a PHP repository (`js-tags-scan`, and `js-lsp-proxy`, a language server for the JavaScript of templates in front of `tsc --lsp --stdio`).
Our own project, so it is built from the tag and kept at the latest release (`upstream-watch`).

| Suite | Version | What |
|---|---|---|
| `stonking` (priority 500) | `0.4.0-1~smallgearlab26.10.1` | `php-include-lsp`: six programs in `/usr/bin` |

The programs: `php-include-lsp` (the LSP proxy and the entry point: `lsp`, `mcp`, `daemon`, `ensure`, `init`, `lsp-mcp`), `php-include-daemon`, `php-include-mcp`,
`php-lsp-mcp`, `js-tags-scan` and `js-lsp-proxy`. `php-include-lsp` starts the daemon and the MCP servers from the directory it is in, so they must stay together.
The package does not hold the language servers: Intelephense (`npm`, with the licence key of the user) and TypeScript 7 (`tsc --lsp --stdio`, for `js-lsp-proxy`) are
installed by the user;.

## The Claude Code plugin

The plugin `php-include-lsp@ishii-local` (`~/.config/claude-marketplace-ishii/plugins/php-include-lsp/`) names `/usr/bin/php-include-lsp` as the command of the language server
(`.lsp.json`) and of the MCP server (`.mcp.json`). Before the package it named `~/.local/opt/php-include-lsp/target/release/php-include-lsp` (a build by hand). The mapping
file of each repository (`.intelephense-inject.json`) is not part of the package.

## Build

```
SGL_CODENAME=stonking packaging/php-include-lsp/build.sh fetch    # on the host: the tag tarball, checked against the tag, and `cargo vendor` of the crates
SGL_CODENAME=stonking packaging/php-include-lsp/build.sh crates   # on the host: the packages sgl-crate-* of the crates that stonking-crates has not
scripts/build-in-release.sh stonking php-include-lsp build   # offline, with the crates from packages
sgl-reprepro includedeb stonking <the deb>
```

The tag is `v<version>`. Built with the fixed Rust toolchain (`sgl-rust-1.100` of `RUST_VERSION`, `docs/sgl-rust.md`: `build.sh` sources `scripts/lib/rust.sh` and sets `use_sgl_rust=1`
for `rust-tool.sh`, so that the container installs the package and `cargo` is the one of `/usr/lib/sgl-rust/1.100/bin`) and the crates of `Cargo.lock` (`--locked`); the tests are not run in the build (they run in the source
repository). tree-sitter (and the PHP grammar) is compiled from C by the crate, so the build needs the C compiler of the build container.
