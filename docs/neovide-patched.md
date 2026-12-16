# neovide: the patched source build

`packaging/neovide/build.sh` builds Neovide from the tagged source with a small patch series and packages it as
`neovide`. It is registered in the stable suite of each release (`stonking`, and `resolute`, which is frozen). The
repack of the official binary (`build-official.sh`) is the fallback.

```sh
packaging/neovide/build.sh fetch 0.17.7                  # the source, and the crates of the patched tree (network)
packaging/neovide/build.sh build 0.17.7 26.10.4          # -> neovide_0.17.7-1~smallgearlab26.10.4_amd64.deb
SGL_REPREPRO_RELEASE=stonking sgl-reprepro includedeb stonking ~/.cache/nvim-dl/neovide/patched-0.17.7/out/neovide_*.deb
sudo apt update && sudo apt install --reinstall neovide   # or: sudo dpkg -i the .deb
```

The number after `~smallgearlab` is `<VERSION_ID>.<N>` and has to go up with every build. `fetch` has to be run again
whenever a patch changes: the vendor tarball carries the hash of the patches it was made for, and `build` stops when
they differ. A change that only touches a patch (no new crate) still needs it, because the hash is of the patches.

## What the patches do

`packaging/neovide/patches/` (written against 0.17.2, adjusted to build on 0.17.4 and refreshed for 0.17.6; applied in order):

| Patch | Change |
|---|---|
| 0001 | `--reuse-instance`, `--new-window` and `--chdir` work on Linux (they were macOS only): several windows in one process, one Neovim per window |
| 0002 | Make the OpenGL context current before drawing, flushing, swapping and resizing each window (with several windows every window but the last drew into the wrong context) |
| 0003 | `neovide.cycle_window` notification: focus the next or previous window |
| 0004 | `neovide.open_window` notification: open a window in a directory |
| 0005 | `neovide.focus_route` notification and `g:neovide_route_id`: focus a chosen window |
| 0006 | `neovide.open_window` takes extra arguments for the new Neovim (`--cmd`, `-c`) |
| 0007 | Terminate the shared EGL display only when the last window's renderer is dropped (closing one of several windows used to crash the whole process with a segfault in `memmove`) |
| 0008 | Draw the git branch symbols U+F5D0..U+F5FB natively (lines, curves, joints, commit circles). The set was designed for vim-flog and is also drawn by kitty. The shapes are written from the layout of the symbols, not copied from any implementation |
| 0009 | Draw images over the area of a Neovim window: `neovide.image_set` (window handle + options map) and `neovide.image_clear`. PNG, JPEG, WebP, GIF, BMP and ICO are decoded with the `image` crate (its codec features are enabled in `Cargo.toml`) and drawn with Skia, with mipmaps when shrinking. Modes for comparing two images: `single`, `difference` (`Difference` blend with a gain), `blend` and `swipe`. Each rendered window remembers its Neovim window handle |
| 0010 | Animated GIFs (all frames with their delays, up to 512 MB; the renderer reports that it is animating; `paused` and `frame` stop at a frame) and SVG (rasterized with `resvg`, longer side 4096 px, system fonts; `resvg` is added to `Cargo.toml`) |
| 0011 | Remove the unused code of the Linux port (the build has no warnings): the launch config of a route and `require_active_handler` are macOS only again, and the Linux `RouteLaunchConfig` is gone |
| 0012 | Make the window's own GL context current before releasing its Skia resources when a window is dropped. Skia frees the GPU resources with `glDelete*` calls, which act on the current context; if another window drew last, they deleted that window's buffers and shaders by the same object names, and its next draw crashed in the driver (a `memcpy` from NULL). Closing a window that did not have the focus (for example after moving the focus to its parent first) crashed the whole process |
| 0013 | Draw git graphs natively over the area of a Neovim window: `neovide.graph_set` (window handle + options map: lines and commit circles in cells and rows, colors), `neovide.graph_top` (follow the scrolling) and `neovide.graph_clear`, and `g:neovide_graph_overlay` to tell that they exist. The graph is drawn with Skia above the text of the window and below the floating windows, so slanted lines and circles of any size need no font. Used by the Neovim config's `lua/gitgraph_native.lua` (a JetBrains-like git log) |

`packaging/neovide/winit-patches/` patches winit 0.30.13, which the build copies from the cargo registry and points
to through `[patch.crates-io]`:

| Patch | Change |
|---|---|
| 0001 | Wayland: send the serial of the latest key press, and the surface that had the keyboard focus, with the xdg-activation token. Without them GNOME only shows a "window is ready" notification instead of moving the focus |

## Notes

- The Rust toolchain is the one of the repository (`scripts/lib/rust.sh`, stable, no rustup): the source's
  `rust-toolchain.toml` names a nightly, but nothing of the source uses an unstable feature. The only thing the build
  still takes from the network is skia's prebuilt binaries.
- The build is not `--locked` in `fetch`: pointing winit at a path changes its entry in `Cargo.lock`, and patch 0009
  enables more codecs of the `image` crate (new crates come into `Cargo.lock`). The `Cargo.lock` that results is in the
  vendor tarball, and `build` uses that one (`--frozen --offline`), so the versions are fixed from then on.
- Run long builds as a background task with a waiter on the `rc=` line of the log, so the end is noticed.
- Not sent upstream. A GitHub fork or a pull request needs the owner's permission and a look at Neovide's
  contribution policy first.
- 0.17.4: its `Cargo.toml` has no `[patch.crates-io]` table, so the build script creates it. If the winit entry is missing the
  build is silently unpatched (no focus change on Wayland), so the script now stops when it cannot add it. A patched build
  shows `Compiling winit v0.30.13 (<path>/winit-0.30.13)` in the cargo log. Patch 0009 uses `background` (renamed from
  `default_background`).
- 0.17.6: the series no longer applied as it was (`src/cmd_line.rs`, patch 0001). Do not fix it with `git apply` and
  `--reject`: put the old series on the old tag as commits (`git am --3way patches/*.patch` on 0.17.4), then
  `git rebase --onto 0.17.6 0.17.4` and `git format-patch`. Only 0001 conflicted, because upstream added a
  macOS-only function right above `argv_chdir`; it stays macOS-only, and `argv_chdir` keeps `#[cfg(unix)]`.
  The other 11 patches merged by themselves, and all 12 have the same added and removed lines as before (only
  context and line numbers changed). winit is still 0.30.13, so its patch is unchanged. The build has no warnings.
  A build is patched when the cargo log has `Compiling winit v0.30.13 (<path>/winit-0.30.13)` and the binary contains
  `open_window`, `focus_route`, `image_clear` and `route_id` (the official release has none of them).
