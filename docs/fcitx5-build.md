# fcitx5 packaging (fcitx5, fcitx5-qt, fcitx5-gtk, fcitx5-configtool)

Debian sid's packaging of fcitx5 and three of its companions, built for Ubuntu 26.04 (`resolute`), with two things taken out:
the **GTK2** IM module and everything of **KDE**.

| Source | Upstream | Debian's | What is different |
|---|---|---|---|
| `fcitx5` | 5.1.25 | 5.1.25-2 | `fcitx5-frontend-all` does not depend on the GTK2 frontend; `fcitx5-modules` does not depend on `plasma-wayland-protocols`; `debhelper-compat (= 13)` |
| `fcitx5-gtk` | 5.1.8 | 5.1.8-2 | no `fcitx5-frontend-gtk2` (`-DENABLE_GTK2_IM_MODULE=OFF`, no `libgtk2.0-dev`); `debhelper-compat (= 13)` |
| `fcitx5-qt` | 5.1.17 | 5.1.17-1 | none |
| `fcitx5-configtool` | 5.1.18 | 5.1.18-1 | no `kde-config-fcitx5` (see below) |

The version is `<upstream>-<Debian revision>~smallgearlab26.04.1` (`docs/README.md`, "Version rules"). Ubuntu 26.04 has fcitx5
5.1.19, fcitx5-qt 5.1.13, fcitx5-gtk 5.1.6 and fcitx5-configtool 5.1.13; when it reaches the same upstream release its package
takes over by itself (`~` sorts below it).

## Why built here

The packages came from the PPA `ikuya-fruitsbasket/fcitx5`. Its `debian/` is Debian's with one changelog line ("Build for
Resolute") and, for fcitx5, `debhelper-compat` set back to 13: nothing of its own. The PPA had no `resolute` when this machine was
upgraded to 26.04 (404 on 2026-10-13; the first changelog entries for it are from the end of November). Building Debian's source here needs nothing from it, and a release that is not
the host's can be built in a container before the host is upgraded (`docs/README.md`, "Building in a container of a release").

## What is left out, and why

- **GTK2** (`fcitx5-frontend-gtk2`): no GTK2 program runs on this machine (checked in `/proc/*/maps`); only the metapackage
  `fcitx5-frontend-all` asked for it.
- **KDE**: the machine runs COSMIC. In `fcitx5-configtool`:
  - `-DENABLE_KCM=OFF` drops the Plasma configuration module (`kde-config-fcitx5`) and with it the build dependencies on
    Plasma, Kirigami, KCMUtils, Declarative, Svg, IconThemes, I18n, CoreAddons, Package and Qt Quick. Its translations
    (`kcm_fcitx5.mo`) are still installed by upstream's `po/`, so `debian/not-installed` lists them.
  - `-DCMAKE_DISABLE_FIND_PACKAGE_KF6DBusAddons=ON` and `...KF6WindowSystem=ON` drop the single-instance support of the config
    window (opening it twice opens two windows). The runtime dependencies on `libkf6dbusaddons6` and `libkf6windowsystem6` go.
  - `libkf6itemviews6` and `libkf6widgetsaddons6` stay: the config tool needs them, and they are plain Qt Widgets libraries
    without Plasma.
  - With one binary package left, debhelper installs into `debian/fcitx5-config-qt/` instead of `debian/tmp/`, so `rules` has
    `dh_auto_install --destdir=debian/tmp`.
- `fcitx5-modules` of Debian depends on `plasma-wayland-protocols` (a 250 KB package of protocol XML files); nothing in the package
  reads it at run time, so the dependency is dropped and the build dependency stays.

## Build

Through the container, one at a time, in this order (each needs the earlier ones **registered**; `own-build-deps` says which
binary packages, and `scripts/build-in-release.sh` installs just those from our repository):

```
scripts/build-in-release.sh resolute fcitx5
sgl-reprepro includedeb resolute ~/.cache/sgl-build/resolute/home/.cache/fcitx5-dl/build/*.deb
scripts/build-in-release.sh resolute fcitx5-qt          # and fcitx5-gtk, which needs none of ours
scripts/build-in-release.sh resolute fcitx5-configtool  # needs libfcitx5-qt6-dev of fcitx5-qt
```

`packaging/<name>/build.sh` can also be run on a host that has the build dependencies (`sudo apt-get build-dep ./` in the
packaging directory); it takes the orig tarball from Debian's pool and checks its sha256 (`scripts/lib/debian-repack.sh`).
`mozc` builds against `libfcitx5core-dev`, `libfcitx5utils-dev`, `libfcitx5config-dev`, `fcitx5-modules-dev` and
`libfcitx5-qt6-dev`: those are ours now (`packaging/mozc/own-build-deps`).

## A new upstream release

Take the new `debian/` of Debian sid (`https://deb.debian.org/debian/pool/main/f/<source>/<source>_<version>.debian.tar.xz`, sha256
in sid's `Sources`), put the changes above back (the changelog entries of this directory say which), and set the orig sha256 in
`build.sh`. `upstream-watch` follows Debian's version of each source.

## Switching the machine

The PPA's packages (`~ppa1`) and ours have the same upstream versions; ours sort higher (`-2` > `-1ubuntu1~ppa1`), so after
`sudo apt update` an `apt upgrade` replaces the PPA's. None of these steps has been done on this machine yet:

1. `sudo apt upgrade` (or `apt install` of the fcitx5 packages): the PPA's packages are replaced; `fcitx5-frontend-gtk2` and the
   KDE libraries become unneeded (`apt autoremove`).
2. Switch the PPA off (`Enabled: no` in `/etc/apt/sources.list.d/ikuya-fruitsbasket-ubuntu-fcitx5-resolute.sources`).
3. Log out and in again, and check that input works in a GTK3, a GTK4 and a Qt application, in Chrome and in the terminal.
