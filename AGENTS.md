# Working on this repository

A personal apt repository for one Ubuntu 26.10 (`stonking`, amd64) machine, and the recipes that build its
packages. The repository of 26.04 (`resolute`) is frozen: nothing is built for it any more (`docs/README.md`, "Frozen releases"). `README.md` says what is in it; `docs/README.md` is the way into how it works, with one build note per
package family. This file is only the working rules.

## Layout

- `packaging/<package>/` holds `build.sh` and the `debian/` tree it builds from. `debian/` there is the source of
  truth: every build copies it into a work tree under `~/.cache/<name>-dl/`, and that copy is never edited.
- `repos/small-gear-lab/<codename>/conf/` is reprepro's configuration of one Ubuntu release (today `.../resolute/`). The generated `db/`,
  `dists/` and `pool/` are not kept. Each release has its own, so that two builds of the same name and version for two
  releases cannot collide in a shared pool (`docs/README.md`, "Several Ubuntu releases").

## Building

- Every `build.sh` takes `--help` (the comment at its top). Read it before running a script you have not used: a
  few take positional arguments (a version, a revision), so an unknown option is read as one of those.
- `build.sh build` starts from a fresh work tree. **Add `--no-clean` when the binaries do not have to be rebuilt**:
  a change to `debian/control`, `debian/changelog` or other metadata only. It keeps the work tree of the last build
  (and its compiled objects), copies `debian/` in again and builds, so the compiler runs only for what changed.
  `configure` and the packaging steps still run: curl, for example, takes about a minute and a half this way
  (24 files compiled), a package that is only repacked takes seconds. It saves nothing where `Configure` makes
  everything again: openssl4 compiled about 2600 files and took 2m38s with it.
- Do not use `--no-clean` when the source, a patch, the compiler flags or `debian/rules` changed: build fresh.
  Where a package is built in a work tree that is always kept (`mozc`) or has nothing to compile (the fonts
  packages, `kitty-slang-compiler`), the option is accepted and does nothing.
- `packaging/cosmic/build.sh` also keeps the compiled crates between builds, in `~/.cache/cosmic-dl/target/<component>`
  (the `target` of the work tree is a link to it; the source is unpacked fresh every time). So a change of the source
  or of a patch of the component's own code is rebuilt for what changed, and a new version reuses the vendored crates.
  Cargo does not see a change in a vendored crate of the same version, so the script drops the compiled files of every
  `vendor/<crate>/` that a patch touches. If something is changed there in another way, or a build looks stale, run it
  with `--fresh-target`: that drops the kept crates of that component first. Judge a release by a build with it.
- Keep the log of a long build: `./build.sh build 2>&1 | tee ~/.cache/<name>-dl/log-<what>.txt`. The scripts do
  not write one themselves.

- To build for another Ubuntu release than the host's, or without the host's installed packages in the way, use
  `scripts/build-in-release.sh <codename> <package> build` (a container; `docs/README.md`, "Building in a container of a
  release").

- A package that needs another one of ours at build time says so in `packaging/<dir>/own-build-deps` (`none` if not;
  `docs/README.md`, "Dependencies between our own packages"). `scripts/own-deps.py --check` must pass.

## Releasing a package

1. Bump the revision in `debian/changelog` (`<upstream>-1~smallgearlab<release>.<N>`, e.g. `-1~smallgearlab26.04.2`, suite
   `resolute`; `docs/README.md`, "Version rules") and say what changed.
2. Build, then look at the result with `dpkg-deb -f <deb> Version Depends ...`.
3. Add the debs with `sgl-reprepro includedeb <suite> <debs>`. The suite (`resolute-testing` or `resolute`) is
   named in the header of the package's `build.sh`.

## Before anything leaves this machine

- Run `scripts/check-publishable.sh`. Nothing private goes into the tree: write paths as `~/...` or `$HOME/...`,
  never the absolute home directory.
- Commit messages say what changed. No `Co-Authored-By` or other attribution trailers.
