# taskforce packaging

The task manager of https://github.com/small-gear-lab/taskforce (Rust, our own project) as `taskforce`: `/usr/bin/taskforce`, and the Japanese catalog and the example
plugins under `/usr/share/taskforce/`. Suite `stonking`.

## Build

```
packaging/taskforce/build.sh fetch      # the tarball of the tag, its check, `cargo vendor` (network)
packaging/taskforce/build.sh crates     # on the host: the packages sgl-crate-*
scripts/build-in-release.sh stonking taskforce build
sgl-reprepro includedeb stonking ~/.cache/sgl-build/stonking/home/.cache/taskforce-dl/build/taskforce_*_amd64.deb
sudo apt-get update && sudo apt-get install taskforce
```

For a new version: `default_version` in `build.sh`, `COMMIT` in `debian/rules` (the tarball has no `.git`; `build.rs` would say `unknown`) and `debian/changelog`.

## What the package does not do

- **No systemd unit.** A unit of the user's own (`~/.config/systemd/user/taskforce.service`) runs `/usr/bin/taskforce serve`.
- **taskforce does not search `/usr/share`** for catalogs and plugins: they are linked into `~/.config/taskforce/` (`/usr/share/doc/taskforce/README.Debian`).
