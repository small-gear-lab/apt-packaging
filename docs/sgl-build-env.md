# sgl-build-env: the development files kept for native builds

The packages of the machine's own release (`resolute`) are built on the host, not in a container (`scripts/build-in-release.sh` is for another release). So the host keeps the
development packages that those builds need. They had been installed by hand, over two years and several upgrades, with nothing saying why: 184 manual `-dev` packages.
2026-12-13: they became metapackages, grouped by what needs them.

| Package | `-dev` packages | What needs them |
|---|---|---|
| `sgl-build-env-cosmic` | 10 | the COSMIC components (`packaging/cosmic`) |
| `sgl-build-env-obs-studio` | 23 | `obs-studio` |
| `sgl-build-env-curl` | 15 | the curl chain (curl, ngtcp2-crypto-rustls, rustls-ffi, rustls-ffi-quic, openssl4) |
| `sgl-build-env-kitty` | 15 | `kitty` |
| `sgl-build-env-fcitx5` | 14 | `fcitx5`, `fcitx5-gtk`, `fcitx5-qt`, `fcitx5-configtool` |
| `sgl-build-env-others` | 32 | the smaller packages (ffmpeg, mozc, neovim, storytold-*, ...) |
| `sgl-build-env-unclassified` | 31 | installed 2026-06 to 2026-12 and in the Build-Depends of none of the packaging here (18 of them with the COSMIC builds of 2026-11-30). The stonking builds in a container, which install only what the control files name, show which are really needed. The 44 older ones (24.04 and before) were dropped |
| `sgl-build-env` | - | depends on all of the above; `Recommends` of `sgl-workstation` |

- The groups are the files `packaging/sgl-build-env/groups/<name>`: one package per line. A package that several builds need is in the group of the biggest of them.
  The first split was made from the Build-Depends of `packaging/**/debian/**/control` and the manual `-dev` packages of the machine.
- The `-dev` packages are marked `auto` (`apt-mark auto`): `apt-get autoremove` keeps them as long as a metapackage depends on them, and drops them when it does not. `sgl-build-env` is the one manual mark.
- **A development package is only needed while building**: when it is not, it is dropped (2026-12-13: 44 old ones, 96 packages with their dependencies). It is installed again when a build asks.
- **Dropping a package** (`cosmic-store` went on 2026-12-13): remove its build's group entries (or the whole group file), build, include, `apt-get install sgl-build-env`, `apt-get autoremove`.
- **The names are release specific** (the `-dev` packages differ between releases): the packages are in the repository of the release, and a new release gets its own list from the build that is
  done there (`sgl-build-env` is not part of `scripts/release-plan.py`'s need: containers install what a build needs with `apt-get build-dep`).
- `unclassified` is the one to look at: nothing here asks for those 31. If a build in a container goes through without one of them, it is not needed: drop it from the group.
