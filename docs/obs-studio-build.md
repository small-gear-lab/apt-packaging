# obs-studio (replacing the OBS project's PPA)

`obs-studio` 33.0.2 with everything the PPA's has: the browser source, AJA, WebSocket, VST, PipeWire, virtual camera, built against our `ffmpeg` 9.1.

| Suite | Version |
|---|---|
| `resolute` | `33.0.2-1~smallgearlab26.04.1` |

## Source

The orig tarball (184 MB, `obs-studio_33.0.2.orig.tar.gz`, sha256 pinned in `build.sh`) and the `debian/` are the ones of the PPA of the OBS project (`obsproject/obs-studio`). Checked on 2026-12-13:

- the tarball is the upstream tag `33.0.2` **with its submodules** (obs-browser, obs-websocket, libdshowcapture): by file content, 0 differences and nothing missing;
- what it adds is `build_dependencies/`: the CEF 7871 binary distribution of OBS (identical to `cdn-fastly.obsproject.com/downloads/cef_binary_7871_linux_x86_64_v2.tar.xz`, whose sha256 is in `build-aux/com.obsproject.Studio.json`,
  except that `libcef.so` has had `strip --strip-unneeded` applied: stripping the CDN's file gives the same sha256) and the AJA SDK.

**CEF is a prebuilt binary** (Chromium is not built here). It is the one binary in this package; without it there is no browser source (Debian's own obs-studio turns the browser, AJA and WebRTC off).

## What differs from the PPA's `debian/`

- The OAuth client ids and secrets of the OBS project for Twitch, Restream and YouTube, which the PPA passes to cmake, are left out (`debian/rules`, with a comment): they belong to the official builds, and the repository is public.
  Only the "connect account" logins of those three services are off; stream keys, the browser source and the rest work. Own keys can be added with the `-D…CLIENTID` options named in the comment.
- `linux-generic` and `v4l2loopback-dkms` are not build dependencies; the maintainer is ours.

## Build and following upstream

```
scripts/build-in-release.sh resolute obs-studio && sgl-reprepro includedeb resolute ~/.cache/sgl-build/resolute/home/.cache/obs-studio-dl/build/obs-studio_*.deb
```

The PPA's orig stops at 33.0.2, and upstream is at 33.0.3 (`upstream-watch` says so). For a new version the orig has to be assembled here: the upstream tag with submodules, the CEF archive that
`build-aux/com.obsproject.Studio.json` names (its sha256 is there), `strip --strip-unneeded` on `libcef.so`, and the AJA SDK, laid out as `build_dependencies/cef_binary_<n>_linux_x86_64` and `build_dependencies/aja`
(as `debian/rules` expects). Not done yet.
`obs-backgroundremoval` (our package, 1.4.1) works with it without a rebuild (same `libobs.so.30`).
