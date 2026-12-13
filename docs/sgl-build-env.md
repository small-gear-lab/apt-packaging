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
| `sgl-build-env-unclassified` | 75 | in the Build-Depends of none of the packaging here: development files from before this tracking (24.04, the upgrade to 26.04) |
| `sgl-build-env` | - | depends on all of the above; `Recommends` of `sgl-workstation` |

- The groups are the files `packaging/sgl-build-env/groups/<name>`: one package per line. A package that several builds need is in the group of the biggest of them.
  The first split was made from the Build-Depends of `packaging/**/debian/**/control` and the manual `-dev` packages of the machine.
- The `-dev` packages are marked `auto` (`apt-mark auto`): `apt-get autoremove` keeps them as long as a metapackage depends on them, and drops them when it does not. `sgl-build-env` is the one manual mark.
- **Dropping a package** (`cosmic-store` went on 2026-12-13): remove its build's group entries (or the whole group file), build, include, `apt-get install sgl-build-env`, `apt-get autoremove`.
- **The names are release specific** (the `-dev` packages differ between releases): the packages are in the repository of the release, and a new release gets its own list from the build that is
  done there (`sgl-build-env` is not part of `scripts/release-plan.py`'s need: containers install what a build needs with `apt-get build-dep`).
- `unclassified` is the one to look at: nothing here asks for those 75; each is either someone's own development (GTK, Qt, ...) or leftover.
