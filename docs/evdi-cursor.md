# evdi: the cursor on a DisplayLink output

Notes on why the pointer was slow on the DisplayLink outputs under COSMIC (and not under GNOME Shell), and the two
patches that go with it: `packaging/evdi/patches/` and `packaging/cosmic/debian/cosmic-comp/patches/0002-*`.

The machine: two outputs on the Intel GPU (i915: eDP-1, HDMI-A-1) and two on DisplayLink (evdi: DVI-I-1, DVI-I-2),
all 1920x1080 at 60 Hz, the DisplayLink ones turned by 90 degrees.

## What was measured (cosmic-comp 1.12.0, the pointer swept over one output for 3 s)

- The cursor plane of the evdi device was never part of a commit; the i915 cursor planes were. cosmic-comp empties the
  list of cursor planes of an evdi device on purpose (`QUIRK: Cursor planes on evdi sometimes don't disappear
  correctly`, `src/backend/kms/mod.rs`). Seen with the kernel's `drm.debug=0x10` (atomic): no `PLANE:..:plane-1` of
  evdi in the log, no failed check either.
- So the cursor is drawn into the picture of the output, and every move of the pointer on a DisplayLink output
  is a new frame: rendered on the Intel GPU, copied into a buffer of evdi (a `MAP_DUMB` per frame in `strace`), sent over USB.
- Moving the pointer from the HDMI output to a DisplayLink output: the first commit to the target came after 7.5 ms
  (median) for an i915 output and after 63 ms for an evdi output (`strace` of the compositor, six crossings each way).
  The cause of that wait is not known yet.

## Why the quirk was there (evdi, `evdi_modeset.c`, `evdi_gem.c`)

With the cursor events of the DisplayLink driver off (`cursor_events_enabled` is false), evdi draws the cursor
plane into the picture itself, and `evdi_cursor_atomic_update` has to say what changed:

1. When the plane is turned off (`fb == NULL`) nothing was marked as changed, so the cursor stayed on the screen:
   the quirk of cosmic-comp.
2. The rectangles of the old and the new place of the cursor were used only for a buffer made by a task named
   `gnome-shell` (`evdi_was_called_by_mutter`, the name of the thread that makes the buffer). For any other compositor
   the whole picture was marked at every move. cosmic-comp's threads that make buffers are called
   `surface-<output>`, so a name check on that thread never matches; the first thread of the process is
   `cosmic-comp`.

## The patches

- evdi: mark the rectangle where the cursor was when the plane is turned off, and read the name from the first thread
  of the process, accepting `cosmic-comp` as well as `gnome-shell`. The package builds the module with DKMS; the module
  that runs is replaced only when evdi is unloaded (that takes the DisplayLink outputs away) or after a restart.
- cosmic-comp: use the cursor plane of evdi again. `COSMIC_DISABLE_EVDI_CURSOR_PLANE=1` gives the old behaviour, for an
  evdi that is not patched (with it the cursor stays on the screen when it leaves the output, and the whole picture is
  sent at every move).

Both are needed: the cosmic-comp patch alone would bring the cursor that does not disappear back.

## Reproducing the measurements

Count the commits and `MAP_DUMB` calls of the compositor while the pointer is swept over one output:

    sudo strace -f -y -ttt -T -e trace=ioctl -p <pid of cosmic-comp>

and the functions of evdi while it runs (`evdi_cursor_atomic_update` is called only when the cursor plane is used):

    sudo trace-cmd record -p function -l evdi_cursor_atomic_update -l evdi_plane_atomic_update \
        -l evdi_painter_mark_dirty -l evdi_painter_send_update_ready_if_needed sleep 5

The release build of cosmic-comp has its `debug` and `trace` logs compiled out (`release_max_level_info` in
`Cargo.toml`), so `RUST_LOG` shows nothing of smithay's cursor plane decisions; use the kernel's `drm.debug=0x10`
instead (set it back to 0 afterwards).
