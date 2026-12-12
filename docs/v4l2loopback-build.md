# v4l2loopback-dkms 0.15.4 packaging

Upstream v4l2loopback 0.15.4 as a DKMS package, with the virtual camera of this machine set up. Ubuntu 26.04 has
`v4l2loopback-dkms 0.15.3-1ubuntu2`; this is the same package at the newer release, plus two configuration files.

| Suite | Version | What |
|---|---|---|
| `stable` (priority 500) | `0.15.4-1~smallgearlab2` | `v4l2loopback-dkms` (`Architecture: all`), the same for every release. `apt upgrade` takes it. |

## Why it is a package

The module used to be built from a copy of the source that was put into `/usr/src/v4l2loopback-0.15.4` by hand and
registered with `dkms add`. DKMS rebuilt it for each new kernel, but nothing owned the source: no package kept `dkms`
installed, nothing recorded that the module was needed, and a release upgrade had nothing to carry over. As a package
it comes from this repository like the rest, and the next release only needs the same deb in the new suite.

There is no patch. The only difference from Ubuntu's package is the newer upstream release and the two configuration
files.

## What is in the deb

- `/usr/src/v4l2loopback-<upstream>/`: `Kbuild`, `Makefile`, `dkms.conf`, `v4l2loopback.c`, `v4l2loopback.h`,
  `v4l2loopback_formats.h`, taken from the release tarball of the tag. The tarball is checked against a sha256 in
  `build.sh`, and `dkms.conf` must say the same version.
- `postinst` and `prerm`: the ones `dh_dkms` generates (copied from Ubuntu's deb, with the version replaced), so that
  `dkms add / build / install` run for every kernel that has headers, and `dkms remove` runs before an upgrade or removal.
- Two conffiles: `/etc/modprobe.d/v4l2loopback.conf` (`devices=1 video_nr=10 card_label="Virtual Camera"
  exclusive_caps=1`) and `/etc/modules-load.d/v4l2loopback.conf` (loads the module at boot). `video_nr=10` keeps it away
  from the real cameras (`video0` to `video3`); `exclusive_caps=1` is what makes Chrome and Zoom list it.

## Build

```
~/.local/share/apt/packaging/v4l2loopback/build.sh build          # -> ~/.cache/v4l2loopback-dl/out/
SGL_REPREPRO_RELEASE=stable sgl-reprepro includedeb stable ~/.cache/v4l2loopback-dl/out/*.deb
sudo apt-get update && sudo apt-get install v4l2loopback-dkms
```

Nothing is compiled by the script. Installing builds the module for every kernel with headers and signs it with the MOK key
of DKMS (`/var/lib/shim-signed/mok`). The module that is loaded stays until it is
unloaded or the machine is restarted.

Installing over a hand-made `/usr/src/v4l2loopback-0.15.4` works: dpkg overwrites the unowned files, and the
`postinst` removes the old DKMS registration and builds again. The conffiles do not ask, because they were identical.

## Version name

`0.15.4-1~smallgearlab<N>`: the upstream version is newer than Ubuntu's, so `~` is right (see `README.md`, "Version
rules"). When Ubuntu reaches 0.15.4 or later, its package takes over by itself. Its conffile list does not include the
two files above; they stay on the disk as obsolete conffiles, and nothing else changes.

## Moving to a new Ubuntu version or a new release

- A new release: change `UPSTREAM` and `SHA256` (or pass them in the environment), run `build.sh build`.
- A new Ubuntu version (28.04): the deb is `Architecture: all`, so include the same file into the new suite. If the
  kernel API changed so that the source no longer builds, the DKMS build fails at install time; the log is in
  `/var/lib/dkms/v4l2loopback/<version>/build/make.log`.
- Before `apt dist-upgrade` on a release upgrade, check the simulation for `Remv` lines: the upgrader switches
  this repository off, and a package that no enabled repository has can be removed.
