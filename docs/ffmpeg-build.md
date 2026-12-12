# ffmpeg and its libraries (replacing the ubuntuhandbook1 PPAs)

`ffmpeg` 9.1 with more features than Ubuntu's (libfdk-aac and nonfree, libvvenc, libvmaf, libklvanc, the AMF headers), built here so that it does not depend on the
`ubuntuhandbook1/ffmpeg8` and `ffmpeg9` PPAs, which a release upgrade disables. The packaging is the PPA's `debian/` (unchanged); the source is the archive of the upstream release.

| Source | Version | Upstream archive (pinned by sha256 in `build.sh`) |
|---|---|---|
| `ffmpeg` | `10:9.1-0+smallgearlab26.04.1` | ffmpeg.org/releases/ffmpeg-9.1.tar.xz (the same file as Debian's orig) |
| `fdk-aac` | `3.0.0-1~smallgearlab26.04.1` | GitHub tag `v3.0.0` of mstorsjo/fdk-aac (libfdk-aac2, libfdk-xhe-aac0) |
| `vvenc` | `1.13.1-1~smallgearlab26.04.1` | tag `v1.13.1` of fraunhoferhhi/vvenc |
| `vmaf` | `3.0.0-1~smallgearlab26.04.1` | tag `v3.0.0` of Netflix/vmaf; needs `sureal` to build |
| `sureal`, `setupmeta` | `0.9.0-1~…`, `3.8.0-1~…` | tags of Netflix/sureal and codrsquad/setupmeta (Python build dependencies of vmaf) |
| `libklvanc` | `1.6.0-1~smallgearlab26.04.1` | tag `vid.obe.1.6.0` of stoth68000/libklvanc |
| `amf` | `1.4.29-1~smallgearlab26.04.1` | tag `v1.4.29` of GPUOpen-LibrariesAndSDKs/AMF (`amf-codec-headers`) |

## Why these, and how they were checked (2026-12-13)

- The PPA's orig tarballs were compared with the upstream archives by file content: `fdk-aac`, `vvenc` and `ffmpeg` are identical (the PPA's are subsets or the same), `vmaf` is a subset (the PPA removed some files),
  `sureal` has build leftovers (`.eggs/`) in the PPA's. So the upstream archive is used, with the PPA's `debian/`.
- The result matches the PPA build: same `configure` options (every `--enable-*` and `--disable-*`), same 235 encoders; 1 second of audio and video was encoded with libfdk_aac, libx265, libsvtav1, libvvenc, libx264, libaom-av1
  and libvpx-vp9, and the libvmaf filter ran.
- `libfdk-aac` is nonfree: this build must not be redistributed. The repository of this machine is not published (only the recipes are).

## Versions

- **The epoch of `ffmpeg` is the PPA's `10:`**, not Debian's and Ubuntu's `7:`: no ffmpeg of Ubuntu (which lacks those libraries) may replace this one, whatever its revision, and the switch from the PPA is an ordinary upgrade.
- **A library with `~` needs a revision of 1 or more.** `libvvenc1.12` is depended on as `(>= 1.13.1)`, and `1.13.1-0~smallgearlab` is lower than `1.13.1`; `1.13.1-1~smallgearlab` is higher. (A first try with revision 0 made the build of
  `ffmpeg` fail with `libvvenc1.12 (>= 1.13.1) but 1.13.1-0~smallgearlab… is to be installed`.)
- `libfdk-aac2`, `libfdk-xhe-aac0` and `libvmaf3` are one step *lower* than the PPA's (`1:3.0.0-0build1~…` against our `3.0.0-1~…`; `3.0.0-1build1~…` against `3.0.0-1~…`): installing them once needs `--allow-downgrades`. Same upstream code.

## Build

```
for p in setupmeta sureal vmaf amf fdk-aac vvenc libklvanc ffmpeg; do      # the order of scripts/own-deps.py --order
    scripts/build-in-release.sh resolute $p && sgl-reprepro includedeb resolute ~/.cache/sgl-build/resolute/home/.cache/$p-dl/build/*.deb   # not the -dbgsym ones
done
```

About 25 minutes in all (ffmpeg takes 10). `scripts/lib/debian-repack.sh` takes the orig archive from `DEBREPACK_ORIG_URL` (the upstream) instead of Debian's pool.

## The ffmpeg 8 libraries

The PPA `ffmpeg8` also provided `libavcodec62`, `libavformat62`, … (ffmpeg 8.1.2, epoch 10), which Ubuntu's own ffmpeg 8.0.1 has under the same names, and which vlc, mplayer, blender, gstreamer-libav, Qt Multimedia,
OpenCV and others use. They were put back to Ubuntu's `7:8.0.1-3ubuntu2+esm5` (with its security updates). Those applications lose the encoders that only the PPA's libraries had (fdk-aac, vvenc, …),
which they do not use; the `ffmpeg` command and OBS use the 9.1 libraries (`libavcodec63`, …).

## Following the upstream releases

`upstream-watch` has all of these (`ffmpeg`, `fdk-aac`, `vvenc`, `vmaf`, `amf`, `sureal`; `libklvanc` and `setupmeta` in `watch-local.yaml`): the policy is to build a new version the day it appears. For each: the version in
`debian/changelog`, the version and the sha256 in `build.sh`, build, register. If the soname of a library changes (`libvvenc1.12` → `libvvenc1.14`), rebuild `ffmpeg` and `obs-studio`.
