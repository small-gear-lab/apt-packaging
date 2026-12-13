# obs-studio (replacing the OBS project's PPA)

`obs-studio` 33.0.3 with everything the PPA's has: the browser source, AJA, WebSocket, VST, PipeWire, virtual camera, built against our `ffmpeg` 9.1.

| Suite | Version |
|---|---|
| `resolute` | `33.0.3-1~smallgearlab26.04.1` |

## Source

The orig tarball is assembled by `packaging/obs-studio/assemble-orig.sh <version> <file>` (called by `build.sh` when `~/.cache/obs-studio-dl/dl/obs-studio_<version>.orig.tar.gz` is missing; the tarball's bytes differ between machines (tar, gzip and strip versions), so `build.sh` pins a *tree digest* of its content, which `assemble-orig.sh` checks: git's object ids of the source files, the sha256 of every file under `build_dependencies` except `libcef.so` (the sha256 of the CEF archive covers it), and its symbolic links):

1. the upstream tag with its submodules (obs-browser, obs-websocket, libdshowcapture), as the tag pins them; the tag's commit is checked against GitHub;
2. `build_dependencies/cef_binary_<n>_linux_x86_64`: the CEF binary distribution that `build-aux/com.obsproject.Studio.json` of the tag names (url and sha256 are read from it; 7871 for 33.0.2 and 33.0.3), with `strip --strip-unneeded` on `libcef.so`;
3. `build_dependencies/aja`: the AJA SDK (an install prefix: headers and `libajantv2.a`), taken from the orig of 33.0.2 (pinned by sha256 in the script). It does not change with OBS's patch releases. Building it from the sources of AJA's `ntv2` is not done: its version and build options are not written down anywhere I could find.

The PPA of the OBS project (`obsproject/obs-studio`) published origs up to 33.0.2 only; its `debian/` of 33.0.2 is the one used here. Checked on 2026-12-13: the same procedure applied to 33.0.2 gives the PPA's orig, file by file
(6960 files; the PPA's has four more: the `.git` files of the submodules).

**CEF is a prebuilt binary** (Chromium is not built here). It is the one binary in this package; without it there is no browser source (Debian's own obs-studio turns the browser, AJA and WebRTC off).

## What differs from the PPA's `debian/`

- The OAuth client ids and secrets of the OBS project for Twitch, Restream and YouTube, which the PPA passes to cmake, are left out (`debian/rules`, with a comment): they belong to the official builds, and the repository is public.
  Only the "connect account" logins of those three services are off; stream keys, the browser source and the rest work. Own keys can be added with the `-D…CLIENTID` options named in the comment.
- `linux-generic` and `v4l2loopback-dkms` are not build dependencies; the maintainer is ours.

## Build and following upstream

```
scripts/build-in-release.sh resolute obs-studio && sgl-reprepro includedeb resolute ~/.cache/sgl-build/resolute/home/.cache/obs-studio-dl/build/obs-studio_*.deb
```

For a new version: change the version in `build.sh` and its tree digest (run `assemble-orig.sh <version> <file>` once: it prints "tree digest: ..." after checking the tag, CEF and AJA), in `debian/rules` (`OBS_VERSION_OVERRIDE`) and a new first entry in `debian/changelog`; if the flatpak manifest names a new CEF, the same procedure picks it up, but the CEF
directory name in `debian/rules` (`cef_binary_7871_linux_x86_64`) must follow. Read the diff of the two tags for build-system and dependency changes first.
`obs-backgroundremoval` (our package, 1.4.1) works with it without a rebuild (same `libobs.so.30`).
