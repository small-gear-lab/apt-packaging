# ripgsed packaging

`ripgsed` of https://github.com/small-gear-lab/ripgsed (Rust, MIT OR Apache-2.0): a GNU sed 4.9 compatible stream editor that is also a grep.
Our own project, so it is built from the tag and kept at the latest release (`upstream-watch`).

| Suite | Version | What |
|---|---|---|
| `stonking` (priority 500) | `0.2.3-1~smallgearlab26.10.1` | `ripgsed`: `/usr/bin/ripgsed`; `sed` (`5:` epoch): `/usr/bin/sed`; `grep` (`5:` epoch): `/usr/bin/grep`, `egrep`, `fgrep`, `rgrep` |

## GNU sed and GNU grep are replaced

The source builds two more packages with the names `sed` and `grep`. Both are `Essential`. Their epoch keeps them above Ubuntu's, so for apt it is an upgrade and
nothing Essential is removed.

- `/usr/bin/sed` and `/usr/bin/grep` are copies of the program, which takes its mode from the name it runs under. They do not depend on the package `ripgsed`.
- `egrep`, `fgrep` and `rgrep` are scripts that call `grep`.
- `sed` and `grep` pre-depend on the shared libraries of the program only.
- `ripgsed` registers no alternative any more, and its `postinst` removes the ones earlier versions made in `/usr/local/bin`.
- Not shipped: the man pages and the info manual of GNU sed and GNU grep.

### Why copies and not links

AppArmor mediates the file a symbolic link leads to. With `/usr/bin/grep` as a link to `ripgsed`, a confined profile that allows `/usr/bin/grep` denied it
(seen with `sudo aa-exec -p libreoffice-senddoc -- /bin/sh -c 'echo a | grep a'`: `Permission denied` on `/usr/bin/ripgsed`). The profiles of Ubuntu name
`sed` and `grep` by their own paths (`lsb_release`, `xdg-open`, `libreoffice-senddoc`, the browser helpers), so the files have those paths.

A package with another name that `Conflicts`, `Replaces` and `Provides: grep` was tried and does not do: apt removes GNU grep only when told (`grep-`), and
`apt dist-upgrade` fails afterwards, because the Essential `grep` wants a real package.

### Back to GNU

`sudo apt-get install --allow-downgrades sed=<Ubuntu's version>` (the same for `grep`). If the program is broken and apt cannot run, `sudo dpkg -i` the deb of
Ubuntu. Get it beforehand with `apt-get download sed=<version>`; the one of `sed` is kept in `~/.local/share/sgl-packaging/stonking/rescue/`.

## Build

```
scripts/build-in-release.sh stonking ripgsed       # ~/.cache/sgl-build/stonking/home/.cache/ripgsed-dl/build/
sgl-reprepro includedeb stonking <the three debs>  # ripgsed, sed and grep, not the dbgsym one
```

The tag is `v<version>`. Built with the Rust of Ubuntu and the crates of `Cargo.lock` (the packages `sgl-crate-*`, see `build.sh`). The PCRE2 of `-P` is then the
system's (`libpcre2-8-0`); a build that takes the crates from crates.io was seen to build PCRE2 in instead.

After an install, check under a confined profile:

```
sudo aa-exec -p libreoffice-senddoc -- /bin/sh -c 'echo a | grep a; echo a | sed s/a/b/'
```
