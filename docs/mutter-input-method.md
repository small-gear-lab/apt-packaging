# mutter: input-method-v2 for fcitx5's waylandim

`packaging/mutter/build.sh` builds Ubuntu's `mutter` with one patch
(`packaging/mutter/patches/`) that lets an external input method sit between the keyboard and the
text-input-v3 clients of GNOME Shell's compositor. Ubuntu's mutter only talks to IBus, through the shell.
With the patch, fcitx5 can use its Wayland frontend (`waylandim`, input-method-v2) in a GNOME session, and
GTK, Qt, kitty and the other text-input-v3 clients get fcitx5's preedit and candidate window directly.

Status: experimental. It runs on one machine (see "What was tried"); nothing of it is upstream. The
packages are in `resolute-testing`, and the feature is off until it is switched on (below).

## What the patch adds

- `zwp_input_method_manager_v2`, with its keyboard grab and `zwp_input_popup_surface_v2` (the candidate
  window, placed under the text cursor, or above it when there is no room below);
- `zwp_virtual_keyboard_manager_v1` (fcitx5 hands the keys it does not use back through it).

While an input method is bound, text-input-v3 clients are served by it. When none is bound, they are served
by the shell's own IBus input method exactly as before; the two are switched at run time, in both directions
(start, stop or crash of fcitx5), without logging out.

## Who gets it, and when

An input method sees every key and the text around the cursor, and a virtual keyboard can type any shortcut.
So the two globals are **not** shown to every client:

1. The feature has to be on: `input-method-v2` in `org.gnome.mutter experimental-features`. It is read when
   a client connects; a client that is already bound keeps its binding until it goes away.
2. The client's executable must be on a list: `/usr/bin/fcitx5`. More paths can be added with
   `MUTTER_INPUT_METHOD_TRUSTED_EXES` (colon separated, absolute paths) in the environment of the compositor.
   It is the *file* that is compared (device and inode of `/proc/<pid>/exe` against those of the listed path),
   so a program that merely has that name in a sandbox's own tree does not match; one that was replaced on
   disk while it runs (an upgrade of fcitx5), which the kernel reports as `... (deleted)`, still does, by its
   path. The process that connected has to be alive (checked through a pidfd, where the kernel gives one, so
   that a process number that was used again does not count).

The answer is worked out once per connection, when the client first asks for the globals. A kernel that cannot
give a pidfd for the socket (before 6.5) means no client is trusted.

What this protects against: applications in a sandbox that does not show the host's `/usr`, and anything else
that is not the listed program. (A process that connects and then executes the listed program with the
connection handed on is the program that connected, as far as this can tell; a sandbox that can run the host's
`/usr/bin/fcitx5` itself can do the same.) It does
**not** protect against other code running as the same user: such code can start `/usr/bin/fcitx5` itself with a
library of its own preloaded, and already has far more power over the session than a key logger would add.

Turn it on, keeping what is already in the list:

```sh
gsettings get org.gnome.mutter experimental-features
gsettings set org.gnome.mutter experimental-features "['scale-monitor-framebuffer', 'xwayland-native-scaling', 'input-method-v2']"
```

(The two other names are an example of an existing value; use what `get` printed, plus `'input-method-v2'`.)
Then start fcitx5 again, and again after every change of the setting. The schema key comes from the patched
`mutter-common` (it adds the `input-method-v2` flag): `gsettings set` is refused without it.

Turn it off: take the name out of the list again and restart fcitx5.

## Building and installing

```sh
packaging/mutter/build.sh build 50.1-0ubuntu2.6 1      # -> 50.1-0ubuntu2.6+smallgearlab1, debs in ~/.cache/mutter-dl/out/
sgl-reprepro includedeb resolute-testing ~/.cache/mutter-dl/out/{libmutter-18-0,mutter-common,mutter-common-bin,gir1.2-mutter-18}_*.deb
sudo apt update
sudo apt install libmutter-18-0/resolute-testing mutter-common/resolute-testing \
                 mutter-common-bin/resolute-testing gir1.2-mutter-18/resolute-testing
```

- The version is Ubuntu's plus `+smallgearlab<N>`: above the version it is built from, below the next
  Ubuntu one (`2.6+smallgearlab1` < `2.7`). When Ubuntu ships a new mutter, an upgrade would replace ours and
  the feature would be gone (fcitx5 then falls back to its IBus frontend and keeps working); build again from the
  new version.
- **The four packages are on hold** (`apt-mark hold`, since 2026-12-10), so that `unattended-upgrades` and
  `apt upgrade` cannot do that without being noticed (`apt upgrade` lists them as kept back). The cost: **a
  security update of mutter does not come by itself either**. What tells that there is a new Ubuntu version is
  `upstream-watch` (the entry `mutter (Ubuntu)`, which reads Ubuntu's -updates and -security from Launchpad every
  morning). To install a build, take the hold off for the time of the install:
  `sudo apt-mark unhold <the four>`, `apt install <the four>/resolute-testing`, `sudo apt-mark hold <the four>`.
- The four packages are the ones the session uses; they have to be upgraded together (`libmutter-18-0` depends
  on the same version of `mutter-common`). `mutter`, `-dev` and the test packages are built too, and not needed.
- GNOME Shell loads the new `libmutter` only when it starts: **log out and in** after installing. Do not
  restart the shell by other means on Wayland, there is none.
- Back to Ubuntu's (after `apt-mark unhold`, and leave them unheld if the patch is not wanted any more): `sudo apt install libmutter-18-0=50.1-0ubuntu2.6 mutter-common=... mutter-common-bin=...
  gir1.2-mutter-18=...` (the versions of the archive), then log out and in.
- `build.sh` takes the source from `apt-get source`, so `deb-src` has to be on; it needs `apt-get build-dep mutter`
  to have been done. It looks at the system's pkg-config directories and the system's `PATH` only: a `.pc` in
  `/usr/local` or a `python3` from `~/.local` or pyenv (one without `python3-dbusmock`) broke the build before.

## fcitx5 and the session

- fcitx5 needs its `waylandim` addon (on by default) and a `classicui` that can load (it needs
  `libxcb-icccm4`, `libxcb-ewmh2`, `libxcb-xinerama0`, which a `--no-install-recommends` install leaves out).
  The candidate window is drawn by `classicui`.
- `fcitx5-diagnose` shows which frontends are in use: with the patch and the feature on there is one
  `frontend:wayland_v2` input context next to the shell's `frontend:ibus`.
- GTK3/4 and kitty use text-input-v3 as soon as `GTK_IM_MODULE` is not forcing something else.

## How it works, and what it does not do

The input method that binds is wrapped in a `ClutterInputMethod`; `meta-wayland-text-input.c` asks for the
bound one first and the shell's second. Keys go through the same filter that IBus uses.

- Keyboard grab: every key goes to the input method (with the keymap, the repeat info, and the modifiers as
  they are after the key, carried on from key to key by the filter itself, so that the hardware being ahead of a
  key that waits in the queue does not show),
  unless it is an autorepeat (the input method repeats keys itself). Whether the input method is stuck is
  told by its socket, not by what it says: bytes that have been in it for three seconds without being read
  mean it is not reading (the socket is looked at every quarter of a second while there are any), and the keys
  go to the applications until it reads again (a warning is logged; the keys sent to it meanwhile are the ones
  lost). An input method that uses keys up without answering them is not taken for stuck. A key's release goes
  where its press went: to the grab if that is where the press was sent, to the applications if the seat has
  the key down. A key the grab has keeps being the grab's, also when nobody reads it: its autorepeat is not
  let through, or the key would stay down in the seat.
- When a text input is activated, an input method that works with a grab lets go of the one it has and asks for
  another. Keys that come in that moment wait (50 ms at most, or until the new grab is there) and are then
  sent to the grab, in order; they go to the applications when none comes. A key an input method sends back
  for a text input that is gone by then (the user clicked somewhere else before it answered) is not let into
  the next one.
- Keys sent back through the virtual keyboard enter the event pipeline with the keysym and the modifier state
  from before the key (the way hardware events have them; the Super key alone opening the overview depends on
  it) and the flag that says they come from an input method, so they are not filtered twice. The state is the
  seat's with the keys sent back but not yet handled applied to it, so keys sent in a burst see each other's
  modifiers. Keys a virtual keyboard leaves down are released when it goes away. A release the input method
  sends is held back for a moment: fcitx5 repeats a key it did not use as a release and a press with the same
  time, and that is passed on as one more press of a key that stays down (a client that is sent the release
  stops its own repeat).
- What the input method does to the text (delete, commit, preedit) is applied at once to the text input that
  has the focus, and goes out as one group with its own done event; it is not queued as a clutter event.
  The keys the input method sends back and what it commits are kept in the order it gave them: a commit waits
  for the keys before it to reach the seat, and the keys after it wait for it. A commit made for an earlier state of the same text input (more has been sent since) still
  applies, without its deletion: the text it composed is not lost, and what it measured is not the text there
  is. A commit made before the input method had seen the activation of this text input is dropped, and so is a
  deletion when the text around the cursor changed after it was measured. A commit that was in flight when the same field was clicked (which starts the input method
  over) keeps its text and loses the rest. What an input method committed
  before it went away (a replaced or crashed fcitx5) is still put into the text field it was for (not into
  another one in the same window). A deletion that waited behind a key the input method sent back is not done:
  the key may have moved the cursor.
- A preedit the input method set is committed as text when the focus ends, moves to another text field, the text
  field is clicked in (the input method starts over) or the input method goes away: what was being composed is not
  lost (fcitx5 leaves that to the client), and it is not shown again in the next field.
- A second input method that asks while the first is still bound (`fcitx5 -r`: the old one saves its state before it
  exits) is not told it is unavailable; it takes over when the first is gone.
- A key that a virtual keyboard put down and whose release went to the grab is let go here if the input method has
  not sent the release back within 100 ms (fcitx5 with mozc uses a modifier's release up while text is being
  composed, without sending it on).
- When an input method binds while a text field is focused, it is given what the field committed (its
  purpose, the text around the cursor, where the cursor is), so a password field is not taken for a plain one.
- **The keymap a virtual keyboard sends is not read**; keycodes mean what they mean in the seat's keymap. Fine
  for an input method that sends back what it was given; `wtype`-style tools that bring their own keymap
  would type the wrong characters.
- The `modifiers` request of a virtual keyboard is ignored, on purpose: an input method sends back the modifier
  keys themselves, and taking its word for the state would leave a modifier down in the seat with no key to
  let it go.
- The candidate window (an input popup) follows its text input: its place is worked out from where the
  surface says the cursor is, again when the window moves or is resized and when the layout group changes,
  and on another monitor the client is told that the preferred scale changed. Its subsurfaces are placed
  with it, and it can be clicked. In a layout in physical pixels (integer scale without the
  `scale-monitor-framebuffer` feature, which is the default) the popup is scaled by the scale of its monitor.
- Not supported: the accessibility feature "sticky keys" together with an input method's grab (the filter does
  not see the latch the backend puts into the event, so the next key is sent to the input method without it).
- The shell's own text fields (the search entry, say) use the shell's IBus input method, not the bound one.

### Known limits

These were found in review and are left as they are, each one needs a narrow race or an unusual setup:

- A key the grab was sent, and that the input method answers only after the text input changed (the user clicked
  into another field within the few milliseconds the answer takes), is let into the new field. Keys sent back are
  never dropped, so that no key is left down.
- Keys that wait for the next grab after an activation (150 ms at most) go to the old grab when no new one comes;
  an input method that drops its grab at that very moment loses them.
- Accessibility "sticky keys" together with the grab, and keys that the shell takes for itself (input capture, a
  window being dragged), are not seen by the filter: what the input method is told about the modifiers catches up
  at the next key that is.
- Keys held down while the text input changes (Tab, Ctrl+Tab) stop repeating after the change: the input method
  stops its own repeat when it is deactivated, and the keyboard's repeat of a key it was sent is not passed on.
- A keymap exchanged while keys wait for the next grab (150 ms) tells the input method the new modifiers for
  all of them.

## Tests

Protocol abuse, against a built tree, in a headless session of its own (nothing of the desktop is touched):

```sh
packaging/mutter/tests/run-abuse.sh          # every case; -b / -s for another build or source tree
```

Fourteen cases (keymap longer than its file, a keymap shrunk after it was sent, a popup role given twice, a
surface or an input method destroyed first, text that is not UTF-8, a deletion without surrounding text, ...).
Against the first build, three of them took mutter down (`SIGBUS`, `SIGSEGV`, `SIGSEGV`); they are what the
review of the patch found, and are kept for that reason.

## What was tried

- Headless mutter, fcitx5 and a GTK4 entry: typing, Ctrl+Space, conversion and commit, fcitx5 killed and
  started again (also with a window that has no text input in focus), fcitx5 stopped with `SIGSTOP` and
  continued, the feature off, a second client not on the list.
- A KVM guest with Ubuntu 26.04's GNOME Shell and the patched packages: Japanese input in a GTK4 entry and in
  GNOME Text Editor, the candidate window under the cursor and above it at the bottom of the screen.
- Not tried: Qt, Electron, Xwayland applications, multiple monitors and scaling, a long session, a real
  keyboard's autorepeat, input methods other than fcitx5, and the `(deleted)` case of the executable list (an
  fcitx5 replaced by an upgrade while it runs).

The patch was reviewed twice, by two different models, for anything that takes the compositor down; most
of what they found is fixed, and the cases above come from it.
