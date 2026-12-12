# usbmuxd: a pinned snapshot of upstream's master

`usbmuxd` (the daemon that talks to iPhones over USB; `ios-webkit-debug-proxy` needs it) has had no release since 1.1.1 (June 2020), which is what Ubuntu
ships (`1.1.1-7`). Upstream's master is 89 commits ahead: Apple Silicon restore mode, new USB modes (4 and 5), crash and leak fixes, the fix of
CVE-2025-66004 (Ubuntu carries it as a patch), and 17 commits in November 2026 alone. The commits come in bursts with long quiet spells, so the
package is pinned to one commit and moved by hand.

| Suite | Version | What |
|---|---|---|
| `resolute` | `1.1.1+git20261125.78a75a3-1~smallgearlab26.04.1` | master at `78a75a3` (2026-11-25) on Ubuntu's `debian/` |

- **Version:** `<last release>+git<committer date, UTC>.<7 characters of the commit>-<revision>~smallgearlab<release>.<N>`. It sorts after Ubuntu's `1.1.1-7`
  (`+` after `1.1.1`). A newer snapshot has a later date. When upstream tags
  1.1.2, the version becomes `1.1.2-1~smallgearlab...` and `1.1.2` sorts after every `1.1.1+git...`.
- **Source:** `scripts/lib/git-snapshot.sh` (`snapshot_fetch`) takes the tarball of the commit and checks the pinned sha256, the commit id embedded in the
  tarball, and that GitHub knows the commit and its date is the one written in `build.sh`. The build fails on any mismatch.
- **Packaging:** Ubuntu's `debian/` (1.1.1-7) with one patch left (`PIDFile` dropped from the unit, refreshed). The libplist port, the false plist errors fix
  and the `SavePairRecord` path traversal fix are in master; the kFreeBSD patch is not needed. The version of the build comes from `debian/changelog`
  (`.tarball-version`, which upstream's `git-version-gen` reads), so `usbmuxd --version` shows `1.1.1+git20261125.78a75a3`.
  Build-Depends gained `libimobiledevice-glue-dev`.
- **Following:** `upstream-watch` (`watch-local.yaml`, `usbmuxd`) compares the committer date of master's head with the date of the pinned commit. When it
  says NEW: read the new commits, then change `commit`, `date` and `sha256` in `build.sh` (`SGL_SNAPSHOT_SHA256=skip` prints the new sha256), add an entry to
  `debian/changelog` with the new version, build with `scripts/build-in-release.sh resolute usbmuxd`, register, and raise `have`.
- **Not carried over:** the hand-built copy in `/usr/local/sbin/usbmuxd` (the service always ran `/usr/sbin/usbmuxd`) and its man page are gone.

The same recipe fits any package that has to follow a branch: copy `packaging/usbmuxd/build.sh`, change the four values, and use the version rule above.
