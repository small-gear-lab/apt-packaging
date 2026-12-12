# libinput-gestures packaging

`libinput-gestures` of https://github.com/bulletmark/libinput-gestures (Python and bash, GPL-3+): touchpad gestures read through libinput.
It replaces a package that had been made by hand on this machine (2.73) and is no longer in any repository.

| Suite | Version | What |
|---|---|---|
| `stable` (priority 500) | `2.81-1~smallgearlab1` | `libinput-gestures` (`Architecture: all`). `apt upgrade` takes it. |

## Build

```
~/.local/share/apt/packaging/libinput-gestures/build.sh [version]       # -> ~/.cache/libinput-gestures-dl/build/
SGL_REPREPRO_RELEASE=stable sgl-reprepro includedeb stable ~/.cache/libinput-gestures-dl/build/libinput-gestures_*.deb
```

The GitHub archive of the tag must embed the commit the tag points to. `debian/rules` runs upstream's own installer
(`libinput-gestures-setup -d <dest> install`, what `make install` does); nothing is compiled, so the deb is the same whichever
release builds it, and it is in `stable`. The caches that the installer makes (`mimeinfo.cache`, `icon-theme.cache`) are left out:
dpkg triggers make them.

`Depends` are `python3` and `libinput-tools`; `Recommends` are `xdotool` and `wmctrl`, which the configurations usually call.
The configuration file is `/etc/libinput-gestures.conf` (a conffile); a personal one in `~/.config/libinput-gestures.conf` takes
precedence and is not touched by the package.

## Things that are upstream's

- `libinput-gestures --version` prints `2.80` for the tag `2.81`: the constant `VERSION` in the script was not raised for that tag.
- Installing a new version does not restart the running daemon: it keeps the old code until it is restarted (log out and in, or
  `libinput-gestures-setup restart`).
