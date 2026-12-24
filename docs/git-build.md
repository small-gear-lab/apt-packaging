# git packaging

`git` of https://github.com/git/git, built from the tag `v<version>` with the `debian/` of Ubuntu's package (1:2.55.0-1ubuntu1.1).

| Suite | Version | What |
|---|---|---|
| `stonking` | `1:2.98.0-1~smallgearlab26.10.1` | all binary packages of the source: `git`, `git-man`, `git-doc`, `git-gui`, `gitk`, `git-email`, `git-svn`, `git-cvs`, `gitweb`, `git-all` |
| `resolute` (frozen) | `1:2.56.1-1~smallgearlab26.04.1` | the same |

It replaces the package of the `git-core` PPA (a PPA is disabled by a release upgrade, which would put Ubuntu's older git back: 2.53.0 against our 2.56.1 at the time). Ours is higher than
the PPA's (`-1~smallgearlab` against `-0ppa1~`), and lower than a later Ubuntu version of the same upstream (`~` sorts first), so Ubuntu wins when it catches up.
The epoch `1:` is the one of Debian and Ubuntu.

## Build

```
scripts/build-in-release.sh stonking git              # ~/.cache/git-dl/build/ (about 20 minutes, the docs take most of it)
sgl-reprepro includedeb stonking <all the debs>       # git-gui and the others depend on a version range of git: register them together
```

Not run: the test suite (`nocheck`); the binaries were tried by hand.

## What was changed from Ubuntu's `debian/`

- **No patches.** 1:2.55.0-1ubuntu1.1 has one patch (curl compatibility: credentials stripped from the effective URL); 2.98.0 contains it (checked on 2026-12-24: it
  applies backwards). The security fixes that 2.53.0 had as patches (CVE-2024-52005, CVE-2026-105437, CVE-2026-111760) are in too, written differently (checked
  against the source: `sideband.c` with `allow_control_characters`, `index.maxPathLen` and `verify_ce_namelen`, `st_add()` in `builtin/checkout.c`,
  `read-cache.c` and `xdiff/xmerge.c`). Where reversing a patch does not work because the code around it changed, check by the content.
  **Do this again for any version other than 2.98.x**: `apt-get source git` gives the patches of the current Ubuntu package.
- **No `changelog.upstream`, `changelog.upstream.sh`, `versions.upstream`.** The maintainer generates that file (3.7 MB) from the history of the upstream repository, which a tarball does not have.
- `Build-Depends: cargo, rustc` added. Since 2.55 the build uses Rust by default (`NO_RUST` turns it off; in 3.0 it is mandatory). The crate has no dependencies, so no network is needed.
- The maintainer is ours.
