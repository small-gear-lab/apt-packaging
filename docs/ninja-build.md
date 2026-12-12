# ninja-build packaging

Ninja of https://github.com/ninja-build/ninja (C++, Apache-2.0), built from the tag with CMake generating for Ninja (Release, tests off): the way
it had been built by hand into `~/.local/opt/ninja`. Ubuntu's `ninja-build` is the same version (1.13.2-1); this package has the same
name and replaces it by version.

| Suite | Version | What |
|---|---|---|
| `resolute` (priority 500) | `1.13.2-1+smallgearlab26.04.1` | `ninja-build` (`/usr/bin/ninja`) |

## Version: `+`, not `~`

The upstream version is the one Ubuntu has, so `1.13.2-1~smallgearlab...` would sort *below* Ubuntu's `1.13.2-1` (see `aria2-build.md`). With
`+` it is above `1.13.2-1` and above Ubuntu's security updates `1.13.2-1ubuntu0.N`, and below any later upstream version: when upstream or Ubuntu
goes to 1.13.3, the official package takes over by itself.

## Build

```
scripts/build-in-release.sh resolute ninja-build             # ~/.cache/ninja-build-dl/build/
sgl-reprepro includedeb resolute <the deb>
```

The GitHub archive of the tag must embed the commit the tag points to. `debian/rules` configures with `-DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF`
(`--buildsystem=cmake+ninja`), and adds what Ubuntu's package has: the bash and zsh completions and the vim syntax file, from `misc/`. There is
no man page and no HTML manual (they need asciidoc). The build needs a ninja: Ubuntu's `ninja-build` the first time, this package afterwards.
