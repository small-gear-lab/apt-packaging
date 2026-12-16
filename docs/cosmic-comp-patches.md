# cosmic-comp patches

`cosmic-comp` (the Wayland compositor of COSMIC) is built from the sources of the COSMIC build (`packaging/cosmic`, `scripts/build-in-release.sh <release> cosmic build cosmic-comp`)
with the patches of `packaging/cosmic/debian/cosmic-comp/patches/` (quilt, `series`). Each patch has a DEP-3 header that says what it does and what its limits are.

| Patch | What | Switch |
|---|---|---|
| 0001 | send the process id of a window to a client of `zcosmic_toplevel_info_v1` | none |
| 0002 | use the cursor plane of evdi (DisplayLink) outputs | environment variable, see the header |
| 0003 | tell the window switcher to go to the selected window when the modifier key is let go | none |
| 0004 | an absolute pointer covers the whole layout of the outputs | `SGL_COSMIC_ABSOLUTE_POINTER_ACTIVE_OUTPUT=1` brings back the upstream behaviour |
| 0005 | span windows: draw and handle the part of a floating window that sticks out into another output | `SGL_COSMIC_SPAN_WINDOWS=1` turns it on (off by default) |

## Switches at run time

They are environment variables of the compositor. Without a login manager that reads them from the shell, put them in `~/.config/environment.d/50-sgl-cosmic.conf`
(`NAME=value`, one per line) and log in again: the running compositor keeps the environment it was started with.

`SGL_COSMIC_SPAN_WINDOWS=1` changes what upstream does on purpose (a window is cut off at the edge of its output), so it is opt-in. The window still belongs to its own output;
only the drawing and the input follow it across the edge. It is not active between outputs of different scales, in an overview, while an output is zoomed, with a fullscreen
window, or while the session is locked. The known limits are listed at the end of the header of the patch.

## Switches at build time

`SGL_COSMIC_FLAGS` leaves out the patches of a feature. A patch that has an `X-Sgl-Feature: <feature>` header is skipped when the flags say `-fno-<feature>`:

```
SGL_COSMIC_FLAGS=-fno-span-windows scripts/build-in-release.sh stonking cosmic build cosmic-comp
```

`packaging/cosmic/build.sh` filters the series, and `scripts/build-in-release.sh` passes the variable into the container. Several flags are separated by spaces.
Without the variable every patch is applied (and the opt-in ones are still off at run time).

## A new build

A change of a patch is a new version: `SGL_BUILD_NUMBER=26.10.N` (the `N` after the release) in the build, and a new entry in `packaging/cosmic/debian/cosmic-comp/changelog`.
The same version with other contents is not upgraded by `apt` and not replaced by `reprepro`. The build runs from the live tree, not from a worktree
(`docs/README.md`, "Frozen releases").
