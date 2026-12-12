# git packaging

`git` of https://github.com/git/git, built from the tag `v<version>` with the `debian/` of Ubuntu's package (1:2.53.0-1ubuntu1.2).

| Suite | Version | What |
|---|---|---|
| `resolute` | `1:2.56.1-1~smallgearlab26.04.1` | all binary packages of the source: `git`, `git-man`, `git-doc`, `git-gui`, `gitk`, `git-email`, `git-svn`, `git-cvs`, `gitweb`, `git-all` |

It replaces the package of the `git-core` PPA (a PPA is disabled by a release upgrade, which would put Ubuntu's older git back: 2.53.0 against 2.56.1). Ours is higher than
the PPA's (`-1~smallgearlab` against `-0ppa1~`), and lower than a later Ubuntu version of the same upstream (`~` sorts first), so Ubuntu wins when it catches up.
The epoch `1:` is the one of Debian and Ubuntu.

## Build

```
scripts/build-in-release.sh resolute git              # ~/.cache/git-dl/build/ (about 20 minutes, the docs take most of it)
sgl-reprepro includedeb resolute <all the debs>       # git-gui and the others depend on a version range of git: register them together
```

Not run: the test suite (`nocheck`); the binaries were tried by hand.

## What was changed from Ubuntu's `debian/`

- **No patches.** The 12 patches of Ubuntu are fixes of security problems (CVE-2024-52005, CVE-2026-105437, CVE-2026-111760, a curl compatibility fix). 2.56.1 contains them, written
  differently (checked on 2026-12-13 against the source: `sideband.c` with `allow_control_characters`, `index.maxPathLen` and `verify_ce_namelen`, `st_add()` in
  `builtin/checkout.c`, `read-cache.c` and `xdiff/xmerge.c`). Reversing the patches does not work because the code around them changed: check by the content.
  **Do this again for any version other than 2.56.x**: `apt-get source git` gives the patches of the current Ubuntu package.
- **No `changelog.upstream`, `changelog.upstream.sh`, `versions.upstream`.** The maintainer generates that file (3.7 MB) from the history of the upstream repository, which a tarball does not have.
- `Build-Depends: cargo, rustc` added. Since 2.55 the build uses Rust by default (`NO_RUST` turns it off; in 3.0 it is mandatory). The crate has no dependencies, so no network is needed.
- The maintainer is ours.
