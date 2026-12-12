# gitleaks packaging

`gitleaks` of https://github.com/gitleaks/gitleaks (Go, MIT): the secret scanner that `scripts/check-publishable.sh` runs over the
tree and the history before anything is published. It replaces Ubuntu's `gitleaks 8.16.0`.

| Suite | Version | What |
|---|---|---|
| `resolute` (priority 500) | `8.30.1-1~smallgearlab26.04.1` | `gitleaks`. `apt upgrade` takes it. |

## Why from source

Upstream publishes release tarballs of the binary, but it is open source and builds with Ubuntu's Go, so it is built from the tag
(see the notes on repacking in `README.md`: a vendor's binary is taken as it is only when there is no source). Building it also puts
the version into the binary: Ubuntu's package prints `version is set by build process` for `gitleaks version`; this one prints
`v8.30.1` (`-X=github.com/zricethezav/gitleaks/v8/version.Version=v<version>`).

## Build

```
~/.local/share/apt/packaging/gitleaks/build.sh [version]       # -> ~/.cache/gitleaks-dl/build/
scripts/build-in-release.sh resolute gitleaks                 # the same in a container of a release
sgl-reprepro includedeb resolute ~/.cache/sgl-build/resolute/home/.cache/gitleaks-dl/build/gitleaks_*.deb
```

The GitHub archive of `v<version>` must embed the commit that the tag points to. Built with the Go of Ubuntu (`golang-go`) and
`CGO_ENABLED=0`: a static binary, no `Depends`. The modules come from the Go module proxy as `go.sum` pins them (network needed).
It is in the repository of the release, not in `stable`: the compiler of the release makes the binary.
