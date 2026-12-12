# Go toolchain: golang-1.27 and golang-defaults

Ubuntu 26.04 has Go 1.26 (`golang-1.26-go 1.26.8`, security updates only), and some Go programs that we build ask for more:
`gemini-api-cli` wants Go 1.26.10 or later. So the machine has the latest Go, as a package.

| Suite | Version | What |
|---|---|---|
| `resolute` (priority 500) | `1.27.5-1~smallgearlab26.04.1` | `golang-1.27-go`, `golang-1.27-src`, `golang-1.27-doc`, `golang-1.27` |
| `resolute` (priority 500) | `2:1.27~1~smallgearlab26.04.1` | `golang-go`, `golang-src`, `golang-doc`, `golang-any`, `golang`: what makes `/usr/bin/go` point at Go 1.27 |

## Where the sources come from

- **`golang-1.27`**: the source package of Debian (`golang-1.27 1.27.5-1`, in Debian's unstable: the latest Go). `packaging/golang/build.sh`
  fetches the dsc and the files it names from `deb.debian.org`, checks the sha256 of every file against the dsc, records the sha256 of the
  dsc in `SHA256SUMS` the first time (trust on first use), and compares the orig tarball with what go.dev publishes (the sha256 of
  `go1.27.5.src.tar.gz`, and the file list). Ubuntu has no 1.27 for 26.04: stonking has 1.27.1 and tenacious 1.27.3, older than Debian's.
  The build is bootstrapped with Ubuntu's Go 1.26 (`golang-1.26-go`; Go 1.27 itself would do for the next build); the test suite is not run.
- **`golang-defaults`**: the source package of Ubuntu's stonking (`2:1.27~1`, a native package of 40 KB: `golang-go` and the others are
  symlinks and dependencies), rebuilt for 26.04 by `packaging/golang-defaults/build.sh`. Build `golang` first and register it:
  the packages of `golang-defaults` depend on `golang-1.27-go` at install time (not at build time).

Both scripts write the changelog entry themselves, with `~smallgearlab<VERSION_ID>.1` and the codename of the machine they run on, so the same
script run in the container of another release (`scripts/build-in-release.sh stonking golang`) gives the version of that release.

## Build and install

```
scripts/build-in-release.sh resolute golang                 # ~ 10 minutes: Go builds itself three times
scripts/build-in-release.sh resolute golang-defaults
sgl-reprepro includedeb resolute ~/.cache/sgl-build/resolute/home/.cache/golang-dl/build/golang-1.27*.deb \
    ~/.cache/sgl-build/resolute/home/.cache/golang-defaults-dl/build/golang*.deb
sudo apt-get install golang-go golang-src golang-doc golang golang-any      # `go version` says go1.27.5
```

`golang-1.26-go` stays installed next to it until it is removed by hand or by `autoremove` (nothing needs it any more).

## For a new version

Debian's source of the next 1.27.x (or 1.28): `packaging/golang/build.sh <debian version>` (the script names the package `golang-1.27`:
for a new minor series copy the directory and change the name). When Ubuntu's own `golang-1.27` (or a later one) reaches the release,
its package takes over by version if ours is lower; the `~smallgearlab` suffix makes ours lower than the same Debian version.
