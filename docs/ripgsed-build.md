# ripgsed packaging

`ripgsed` of https://github.com/small-gear-lab/ripgsed (Rust, MIT OR Apache-2.0): a GNU sed 4.9 compatible stream editor that is also a grep.
Our own project, so it is built from the tag and kept at the latest release (`upstream-watch`).

| Suite | Version | What |
|---|---|---|
| `stonking` (priority 500) | `0.2.2-1~smallgearlab26.10.3` | `ripgsed`: `/usr/bin/ripgsed`; `grep` (`5:` epoch): `/usr/bin/grep`, `egrep`, `fgrep`, `rgrep` |

## sed

`ripgsed` registers `/usr/bin/ripgsed` with `update-alternatives` as `sed` at `/usr/local/bin` (priority 50, automatic mode), which precedes `/usr/bin` in `PATH`.
Ubuntu's `/usr/bin/sed` is not touched. Back to GNU: `sudo update-alternatives --set sed /usr/bin/sed`.

## grep: GNU grep is replaced

The second package of the source has the name `grep`: `/usr/bin/grep` is a link to `ripgsed` (it works as a grep under that name), and `egrep`, `fgrep` and `rgrep`
are scripts that call it. It is `Essential` and `Pre-Depends` on the `ripgsed` of the same build. Its epoch keeps it above Ubuntu's `grep`, so for apt it is an
upgrade and nothing Essential is removed.

A package with another name that `Conflicts`, `Replaces` and `Provides: grep` was tried and does not do: apt removes GNU grep only when told (`grep-`), and
`apt dist-upgrade` fails afterwards, because the Essential `grep` wants a real package.

Back to GNU grep: `sudo apt-get install --allow-downgrades grep=<Ubuntu's version>`. If `grep` is broken and apt cannot run, `sudo dpkg -i` the deb of Ubuntu
(`apt-get download grep=<version>` beforehand).

## Build

```
scripts/build-in-release.sh stonking ripgsed       # ~/.cache/sgl-build/stonking/home/.cache/ripgsed-dl/build/
sgl-reprepro includedeb stonking <the two debs>    # ripgsed and grep, not the dbgsym one
```

The tag is `v<version>`. Built with the Rust of Ubuntu and the crates of `Cargo.lock` (`--locked`); the PCRE2 of `-P` is built in (no run-time dependency
but libc).
