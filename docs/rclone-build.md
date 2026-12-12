# rclone: built from the tag

`rclone` (sync, copy and mount for cloud storage) was a binary that upstream's install script had put into `/usr/bin` (v1.74.1, no package owned it), with
its man page in `/usr/local/share/man`. Ubuntu has only 1.60.1, in ESM (the `esm.ubuntu.com` apps repository, pin 510). It is now a package built from the
tag, like `gitleaks`.

| Suite | Version | What |
|---|---|---|
| `resolute` | `1.76.1-1~smallgearlab26.04.1` | `Recommends: fuse3`; replaces Ubuntu's 1.60.1 by version |

- **Build:** `packaging/rclone/build.sh [version]` (the recipe of `gitleaks`): the GitHub archive of `v<version>`, checked against the commit the tag points to; `go build`
  with the Go of Ubuntu (ours, `golang-defaults`), `CGO_ENABLED=0` (a static binary, as upstream's own Linux builds), the version put in with
  `-X github.com/rclone/rclone/fs.Version`. The man page is the `rclone.1` the tag carries; the bash, zsh and fish completions are made by the built binary
  (`rclone completion <shell> -`). Same as the old copy: `go/tags: none`. Without cgo there is no `rclone mount` of the cgo kind; `mount` goes through `fusermount3`.
- **Pin:** `/etc/apt/preferences.d/small-gear-lab` (`system/apt/preferences.d/small-gear-lab`) lowers ESM's pin to 500 for `rclone`, as for kitty; without it
  ESM's 510 beats our 500 and apt installs Ubuntu's 1.60.1 although ours is newer.
- **Following:** `upstream-watch` (`watch.yaml`, `rclone`) reads the latest release. On a new version: change the first entry of `debian/changelog` (and the default of `build.sh`),
  `scripts/build-in-release.sh resolute rclone`, register, raise `have`.
- Configuration (`~/.config/rclone/rclone.conf`) is the user's and is not touched.
