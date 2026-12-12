# onedrive 2.5.12 packaging

abraunegg/onedrive (the OneDrive client for Linux) at a newer upstream release than Ubuntu's, on Ubuntu's own packaging.
Ubuntu 26.04 has `onedrive 2.5.10-1`; this is 2.5.12 with the same `debian/` and the same three patches.

| Suite | Version | What |
|---|---|---|
| `resolute` (priority 500) | `2.5.12-1~smallgearlab1` | `onedrive`. `apt upgrade` takes it. |

It replaces a copy built by hand with `make install` into `~/.local/opt/onedrive`, with its own curl in
`LD_LIBRARY_PATH`. That copy belonged to no package, and the user unit that `make install` had put into
`/usr/lib/systemd/user/` pointed into the home directory. Now the binary is `/usr/bin/onedrive`, the units are the
package's, and libcurl is the system's (this repository's curl).

## What is in the deb

Ubuntu's `debian/`: `onedrive` built with `ldc`, completions for bash, the `onedrive.service` user unit and the
`onedrive@.service` system unit, a logrotate file. Nothing is started or enabled for the system by the package; the user
unit is enabled by `dh_installsystemduser` as usual (a symlink in `/etc/systemd/user/default.target.wants`).

The three patches are Ubuntu's, refreshed against 2.5.11:

- `001_create-version-from-debian-changelog.patch`: the version file is taken from `debian/changelog`, so
  `onedrive --version` prints `v2.5.12-1~smallgearlab1`.
- `002_documentation_packaging.patch`: the `DOCFILES` line of `Makefile.in` without `LICENSE` and `docs/install.md`.
  Upstream adds documents to that line from time to time (2.5.11 ended it with two more); the patch has to follow.
- `003_disable_version_checks.patch`: `disable_version_check = true` by default, so that the client does not tell the
  user that a newer version exists on GitHub.

## Build

```
sudo apt-get build-dep ~/.local/share/apt/packaging/onedrive      # once; see below
~/.local/share/apt/packaging/onedrive/build.sh                    # -> ~/.cache/onedrive-dl/build/
sgl-reprepro includedeb resolute ~/.cache/onedrive-dl/build/onedrive_*_amd64.deb
sudo apt-get update && sudo apt-get install onedrive
systemctl --user daemon-reload && systemctl --user restart onedrive
```

`build.sh` takes the version as its argument (default 2.5.12), which must be the one `debian/changelog` starts with.
The tarball is the GitHub archive of the tag; its embedded commit id is compared with the tag's (asked of the GitHub
API with `gh`). The build runs in an empty environment (see `curl-build.md`).

`debian/control` says `libcurl-dev` where Ubuntu says `libcurl4-openssl-dev`. This machine has the Rustls flavour of
curl, whose dev package conflicts with the OpenSSL one and provides `libcurl-dev`; with Ubuntu's line the build
dependencies cannot be installed. The deb depends on `libcurl4t64 (>= 8.24.0)`, taken from this repository's curl; it
does not install next to Ubuntu's curl 8.18.

## A patch that does not apply is skipped without a word

`dpkg-source --before-build` applies the patches only if the first one applies cleanly; if it does not, dpkg takes
all of them for already applied and goes on. The 2.5.12 build did exactly that: no error, but a binary that said
`v2.5.12` (patch 001 not applied), with `install.md` and `LICENSE` in the docs (002) and the version check on (003).
So `build.sh` applies the patches itself with `quilt push -a` and stops at the first one that fails. After a build,
`onedrive --version` must print the version of `debian/changelog` (`v2.5.12-1~smallgearlab1`), not just `v2.5.12`.

When a patch has to be refreshed, make it from a pristine tarball (not from a work tree that has been built, which
`configure` and `dh_autoreconf` change) and check it with `patch --dry-run -F0`.

## Moving to a new release

- A new upstream release: bump `debian/changelog`, run `build.sh <version>`. Expect the patches to need a refresh when
  upstream edits `DOCFILES` in `Makefile.in` or the lines around `disable_version_check` in `src/config.d`.
- 2.5.12 raised the item database version from 18 to 19 (done on this machine on 2026-12-12: the first start said "the
  item database is incompatible, re-creating database table structures" and synchronised everything again). A new
  release can do that again: read the top of the release notes, back up `~/.config/onedrive` (the database is there),
  and do not run a 2.4.x client against the same account.
- A new Ubuntu version: if Ubuntu has caught up with the upstream release, this package is not needed any more.
