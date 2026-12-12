# chatwork-cli packaging

The Chatwork command line client of https://github.com/small-gear-lab/chatwork-cli (Rust), as `chatwork-cli`: `/usr/bin/chatwork`,
`/usr/bin/cw` (a one-line wrapper for it), completions for bash and zsh, and the example configuration under
`/usr/share/doc/chatwork-cli/examples/`. It replaces a copy built by hand into `~/.local/opt/chatwork-cli`.

| Suite | Version | What |
|---|---|---|
| `resolute` (priority 500) | `0.1.0+git20261212.3c34d8e-1~smallgearlab26.04.1` | `chatwork-cli`. `apt upgrade` takes it. |

## Version

Upstream has no tags. The version is Cargo.toml's (`0.1.0`), `+git`, the date of the snapshot and the short commit id. The
date has to grow with every new snapshot, because a short commit id does not sort: after the history of the repository was
written again (the commit ids changed), the id alone would have sorted below the earlier build and apt would not have taken
it. The commit is pinned in `build.sh` (`COMMIT`, the full id), and the tarball of GitHub must embed that id.

## Build

```
~/.local/share/apt/packaging/chatwork-cli/build.sh                    # -> ~/.cache/chatwork-cli-dl/build/
sgl-reprepro includedeb resolute ~/.cache/chatwork-cli-dl/build/chatwork-cli_*.deb
sudo apt-get update && sudo apt-get install chatwork-cli
```

Built with the Rust of Ubuntu (`cargo` and `rustc` 1.93 from `/usr/bin`, not the rustup one) and the crates of
`Cargo.lock` (`--locked`), fetched from crates.io: the build needs the network. In a container of a release:
`scripts/build-in-release.sh resolute chatwork-cli`.

For a new snapshot: change `COMMIT` in `build.sh`, put the date and the short id into `debian/changelog`.

## Things that are upstream's

`chatwork` exits with an error when it finds no `.env` at all (in the directory or in `~/.config/chatwork-cli/`), even to print
a completion script. `debian/rules` runs it with a throw-away `HOME` that has an empty one for that reason.

## Depends

`libc6 (>= 2.34)` and `libgcc-s1`: the highest symbol version the binary uses is `GLIBC_2.34` (checked with `objdump -T`), which is
what `dpkg-shlibdeps` takes, not the version of the machine that built it.
