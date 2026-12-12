# ripgsed packaging

`ripgsed` of https://github.com/small-gear-lab/ripgsed (Rust, MIT OR Apache-2.0): a GNU sed 4.9 compatible stream editor that is also a grep.
Our own project, so it is built from the tag and kept at the latest release (`upstream-watch`).

| Suite | Version | What |
|---|---|---|
| `resolute` (priority 500) | `0.2.2-1~smallgearlab26.04.1` | `ripgsed`: `/usr/bin/ripgsed` |

## sed and grep

The package registers `/usr/bin/ripgsed` with `update-alternatives` as `sed` and as `grep` at `/usr/local/bin` (priority 50, automatic mode). `/usr/local/bin`
precedes `/usr/bin` in `PATH`, so `sed` and `grep` are ripgsed in the shell and in scripts; Ubuntu's `/usr/bin/sed` and `/usr/bin/grep` are not touched
and still answer to their full paths. The program works as a grep when it is started under that name, and a symlink keeps the name
(`/usr/local/bin/grep` -> `/etc/alternatives/grep` -> `/usr/bin/ripgsed`). Back to GNU: `sudo update-alternatives --set sed /usr/bin/sed`
(and `grep`), or `--auto` for the other way.

## Build

```
scripts/build-in-release.sh resolute ripgsed       # ~/.cache/ripgsed-dl/build/
sgl-reprepro includedeb resolute <the deb>
```

The tag is `v<version>`. Built with the Rust of Ubuntu and the crates of `Cargo.lock` (`--locked`); the PCRE2 of `-P` is built in (no run-time dependency
but libc).
