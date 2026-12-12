# neovim / neovide

Both are in `resolute` (normal suite). Installed: neovim 0.13.0 (2026-12-13); neovide 0.17.2 is the unpatched one in this suite (this machine runs the patched testing build). `resolute-testing` also
has a neovide built from source with patches: see `neovide-patched.md`.

## neovim (`packaging/neovim/`)

Ubuntu's neovim 0.11.6-1 `debian/` carried over to a newer upstream. Differences: no test suite, no
`tree-sitter-*-src` build dependencies. The 0.12 and 0.13 runtime queries need newer grammars than those packages hold, so
`build.sh` fetches the grammars upstream pins in `cmake.deps/deps.txt` (sha256-checked) into `debian/external/ts/`
and `rules` compiles them with `$(CC)` (same layout as upstream's cmake.deps: every `src/*.c` is one module).

- Update: set the version at the top of `debian/changelog` (`<ver>-1~smallgearlab<release>.<N>`, e.g. `0.13.0-1~smallgearlab26.04.1`),
  `scripts/build-in-release.sh resolute neovim` (or `./build.sh <ver>` on the host), then `sgl-reprepro includedeb resolute` the debs.
- What a new release can change, from 0.12.7 to 0.13.0: a new grammar pinned in `cmake.deps/deps.txt` (`diff`: add it to the `for lang` list
  of `build.sh` and to the `ts_parser` calls of `debian/rules`) and the names of installed files (`runtime/nvim.desktop` became
  `org.neovim.nvim.desktop`: `debian/neovim-runtime.install`, `debian/copyright`). `debian/rules` stops at `dh_install` when a listed file is missing,
  which is how the rename showed.
- Checked after 0.13.0: every parser loads in `vim.treesitter.language.add`, the real configuration starts without messages, and
  `tree-sitter build` makes a parser that this nvim loads.
- Source check: the commit id inside the GitHub tarball must equal the commit of the tag (`git get-tar-commit-id`;
  gzip gets SIGPIPE, hence `set +o pipefail` around it).
- Built against Ubuntu's libtree-sitter 0.25.9 and luv 1.51.0 (upstream bundles 0.27.2 / 1.53.0 in 0.13; its minimums are tree-sitter 0.25.0, libuv 1.46.0, luv 1.43.0). It built and
  every grammar loads with its highlight query, but if something odd shows up in treesitter, look here first.
- `vim`/`vi` alternatives keep pointing at vim.basic (priority 30 is below vim's).
- Ubuntu's own security updates of neovim are not followed: 0.13.0-1~smallgearlab26.04.1 is newer than 0.11.6-1.

## neovide (`packaging/neovide/`)

Repack of the official `neovide-linux-x86_64.tar.gz` (sha256 digest from the GitHub API), plus the desktop entry,
icons and LICENSE from the source at the tag. `./build.sh <ver> <N>` then `includedeb`. Everything the binary
dlopen()s (libEGL, libGL, wayland-client/egl, xkbcommon(-x11), X11-xcb, Xcursor, Xi) is in Depends, not Recommends.
Licenses of the Rust crates inside the binary are not enumerated.

## tree-sitter-cli (`packaging/tree-sitter-cli/`)

Built from the tag (`v0.27.2`) with Ubuntu's Rust and the crates of `Cargo.lock` (default features; the official binary also has wasm,
which `nvim-treesitter` does not need), as `0.27.2-1~smallgearlab26.04.1` in the repository of the release. It used to be a repack of the
official binary. Same package name as Ubuntu's (0.25.9-7), newer by version. Why: nvim-treesitter's main branch needs
tree-sitter-cli >= 0.26.1 to build parsers. `scripts/build-in-release.sh resolute tree-sitter-cli`, then `includedeb`.
Parsers themselves are not packaged: nvim-treesitter compiles them into `~/.local/share/nvim/site/parser/`
(`:TSInstall`, `:TSUpdate`). Neovim's own bundled parsers (c diff lua vim vimdoc query markdown) live in /usr/lib/nvim/parser.
