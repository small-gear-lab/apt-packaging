# mainline packaging

`mainline` of https://github.com/bkw777/mainline (Vala, GTK 3, GPL-3): installs the mainline kernels of kernel.ubuntu.com. Built from the tag `v<version>`.

| Suite | Version | What |
|---|---|---|
| `resolute` | `1.4.15-1~smallgearlab26.04.1` | `mainline`, `mainline-gtk` (and the files of the package of the PPA: same list, same `Depends`) |

It replaces the package of the `cappelikan` PPA (a PPA is disabled by a release upgrade, and that PPA ships this one package). The version is higher than the one of
the PPA (`1.4.15-0~2026…`), so apt takes ours.

## Build

```
scripts/build-in-release.sh resolute mainline         # ~/.cache/mainline-dl/build/
sgl-reprepro includedeb resolute <the deb>
```

The upstream has a `debian/` of its own (a native package: the version is in its changelog). It is replaced by `packaging/mainline/debian/` (`3.0 (quilt)` with the orig tarball of the tag).
The upstream Makefile makes `debian/control` and `debian/copyright` again from `debian/control.src` and `debian/copyright.src` while it builds, so those two are
in the directory, with the same content as the finished files (nothing to substitute); without them the build stops with `sed: can't read debian/control.src`.
