# small-gear-lab apt repo

Personal apt repository for this machine (Ubuntu 26.10, `stonking`, amd64; 26.04, `resolute`, is frozen, see "Frozen releases"). It is a record of how this
one machine is set up, not a general-purpose tool: paths and package choices follow from that.
To reproduce the setup elsewhere, see `../system/README.md` (the files that live outside this tree).

## Layout

```
~/.local/share/apt/
├── docs/                      this directory
├── pubkeys/small-gear-lab.asc public key (644, readable by _apt)
└── repos/small-gear-lab/resolute/   reprepro base dir of Ubuntu 26.04 (conf/ db/ dists/ pool/); one per release
```

| Where | What |
|---|---|
| `/etc/apt/sources.list.d/small-gear-lab.sources` | `file:` URI of `repos/small-gear-lab/stonking`, `Suites: stonking stonking-testing`, `Signed-By` = the public key above |
| `/etc/apt/preferences.d/small-gear-lab` | lowers the ESM pin (510 -> 500) for the kitty packages and rclone only, so that they compete on version |
| `~/.local/bin/sgl-reprepro` | runs reprepro with the signing passphrase supplied from a password manager |
| `~/.local/bin/pinentry-secret-tool` | pinentry for rbw: answers the master password from the desktop keyring |
| `~/.gnupg/gpg-agent.conf` | `allow-preset-passphrase` |
| ACL on `~`, `~/.local`, `~/.local/share` | `u:_apt:--x`, so that `_apt` can walk down to the repo |

## Several Ubuntu releases

One repository per Ubuntu release: `repos/small-gear-lab/<codename>/`, each a reprepro base dir with its own `conf/`, `db/`, `dists/`
and `pool/`. The signing key and `pubkeys/small-gear-lab.asc` are shared. This is how releases live side by side:

- **The pool is not shared.** reprepro keeps one `pool/` per base dir, so a `foo_1.0-1~smallgearlab1_amd64.deb` built on
  26.04 and another one built on 28.04 would collide in a common pool (same file name, different checksum). Separate
  base dirs make that impossible. (They do not make versions comparable across releases: that is what the release in the
  version suffix is for, see "Version rules".)
- **A machine reads the suites of its own release.** `/etc/apt/sources.list.d/small-gear-lab.sources` names `http://apt.small-gear-lab.com/`
  (`sgl-apt-serve` serves the repositories of every release as one: `/dists/<suite>` from the repository that has the suite, `/pool` from the first
  that has the file) and the two suites of its own release (`Suites: stonking stonking-testing`). Packages built for another release are never
  candidates there. The URI does not name a release, so that `do-release-upgrade --allow-third-party` can move the suites to the next release and
  find `<URI>/dists/<new suite>/Release` (`docs/release-upgrade.md`).
- **`sgl-reprepro` picks the repository** of `$SGL_REPREPRO_RELEASE`, else of the codename of the machine it runs on
  (`VERSION_CODENAME` in `/etc/os-release`); `repo=` in `~/.config/sgl-reprepro.conf` overrides both with a path.
  The directory above the release is the name of the repository (`small-gear-lab`; `reponame=` in the config file
  changes it). It refuses to run when `<base>/conf` does not exist.
- **Adding a release:** `scripts/new-release.sh <codename> <ubuntu-version>` makes `repos/small-gear-lab/<codename>/conf/distributions`
  from the one of `resolute` (same key; the codenames and the "Ubuntu 26.04" of the descriptions change). Then build
  on that release and include the debs; the first `includedeb` creates `db/`, `dists/` and `pool/`.
- **What carries over:** `Architecture: all` debs (`v4l2loopback-dkms`, the fonts) are the same
  file: `SGL_REPREPRO_RELEASE=<codename> sgl-reprepro includedeb <codename> <the same deb>`. `Architecture: amd64` debs
  are built again on the new release (the libraries they link against change). The build notes and the `build.sh`
  headers say `resolute` for the suite and `debian/changelog` has `resolute` as its distribution: change them (or the
  environment of the script, where it has one) when a package is built for another release.
- **`stable`: what does not change with the release.** `repos/small-gear-lab/stable/` (Codename `stable`, `Architectures: amd64`:
  reprepro has no `all` there, the `Architecture: all` debs sit in the amd64 index) is read by every machine, next to the
  repository of its release (a second stanza in `small-gear-lab.sources`; the build containers get it too). It holds the packages
  whose deb is the same whichever release builds it and whose `Depends` name only things that exist under that name in every
  release: `Architecture: all` ones (`v4l2loopback-dkms`, the fonts, scripts) and repacks of an upstream binary of something that has no source to build, or whose build is not realistic (`pollo-cli`: a static Go binary; `evdi`: the module is built by DKMS where it is installed)
  (`kitty-slang-compiler`: built in a 26.04 and a 26.10 container, it came out with the same files and the same `Depends`). What is open source and builds with Ubuntu's toolchain is built from its tag instead of repacked (`gitleaks`,
  `tree-sitter-cli`, `gemini-api-cli`, `mcp-language-server`, `chatwork-cli`), and, being compiled, is in the repository of the release. Nothing is built again or copied for a new release, and the version is the plain `~smallgearlab<N>` (no
  release in it). A package is in `stable` or in a release's repository, never in both. What is compiled against the libraries
  of a release (`onedrive`, `kitty`, `chatwork-cli`: built with the compiler of the release, a different binary each time) is
  not for `stable`, even when its `Depends` look alike.
  `scripts/own-deps.py --check` fails when a package of `stable` depends on one of the release's repository. It does not
  check that the other names exist in every release's archive; look at the `Depends` when you add a package, and build
  it in the container of two releases and compare (`scripts/build-in-release.sh`) before you move it.
  Include with `SGL_REPREPRO_RELEASE=stable sgl-reprepro includedeb stable <deb>`.
- **The old release** keeps working as long as its directory stays: nothing in the new release's repository
  touches it. Remove `repos/small-gear-lab/<old>` when no machine runs that release any more.
- `/etc/apt/preferences.d/small-gear-lab` is per machine and does not name the release; check its package names
  against the new release's archive when you install it there.

## Dependencies between our own packages

Some packages can be built only after another one of ours is built, registered and installed: the Rustls stack before curl,
curl before onedrive and obs-backgroundremoval, the slang compiler before kitty. This is written down, not remembered: `packaging/<dir>/own-build-deps` has one line per source package,
`<source> [<source> ...]: <source it needs> [...]` or `<source>: none`. `none` is a statement: a package with no line is a mistake.

- `scripts/own-deps.py --check` compares the files with what is registered in `repos/small-gear-lab/<release>` (every
  source must be declared once, every needed name must be a source of ours) and with the Build-Depends of every
  `debian/control` (virtual names such as `libcurl-dev` followed through `Provides`): a Build-Depends on a package of ours
  that is not declared fails, and so does a declared one that no Build-Depends asks for. It also looks for a cycle. 47 of
  the 63 sources have a `debian/control` to compare with; for the other 16 (repacks and the like, built by `build.sh` with
  `dpkg-deb`) the declaration stands alone.
  Run it after changing a `debian/control` or adding a package; it exits 1 on any difference.
- `scripts/own-deps.py --order` prints the build order (levels: what is in a level can be built in any order, once the
  levels above it are registered and installed); `--dot` the graph; without arguments, every edge, also the run-time ones
  (the `Depends` of the registered debs).
- Where a name could be satisfied by Ubuntu's package as well as by ours, the declaration says which is meant: the `libcurl-dev` of onedrive and obs-backgroundremoval is the
  `-dev` package of our curl.
- For a new release, the build container has to get exactly these packages from our repository of that release, and the
  rest from Ubuntu.

## Building in a container of a release

`scripts/build-in-release.sh <codename> <package> [build.sh arguments]` runs `packaging/<package>/build.sh` in a Docker
container of that Ubuntu release (`build-env/Dockerfile`, image `sgl-build:<codename>`, made on the first run from
`ubuntu:<codename>`; `ubuntu:devel` for the development series), so that the next release can be built before the
machine is upgraded to it.

- The container runs as the host's uid (not root) with passwordless sudo inside, because the scripts install their
  build dependencies with `sudo apt-get`, as on the host. It is thrown away after the run (`--rm`).
- `--security-opt seccomp=unconfined`: Docker's default seccomp profile blocks the user namespaces that the sandbox of
  Bazel (mozc) and similar tools need.
- Its `$HOME` is `~/.cache/sgl-build/<codename>/home` (one per release, kept between runs, so the download caches
  `~/.cache/<name>-dl` and compiled objects stay). Nothing else of the real home directory is visible: not `~/.gnupg`,
  not the ssh keys. This repository is mounted read-only at its own path. If `repos/small-gear-lab/<codename>` has been
  published, it is an apt source inside the container, so that a package that needs an earlier one of ours (the curl
  chain) can install it.
- The debs stay in the cache of the release (`~/.cache/sgl-build/<codename>/home/.cache/<name>-dl/...`). Including them
  (`SGL_REPREPRO_RELEASE=<codename> sgl-reprepro includedeb ...`) and signing happen on the host; the container never
  sees the signing key. The whole output of a run is also in `~/.cache/sgl-build/<codename>/log-<package>-<time>.txt`.
- **No GitHub login inside, and none needed.** The scripts only read public data (the commit a tag points to, the sha256
  digest GitHub reports for a release asset, a release asset itself). They do it through `scripts/lib/gh-public.sh`
  (`ghapi`, `ghdl`: plain `curl` and `jq`, no token), not through `gh`, which would need a token that everything the
  build runs, including the upstream's own build scripts, could read. The API allows 60 such requests an hour from one
  address; a build asks for a few. A script that has to read something private must get its own, narrower way in.
- Checked on `resolute`: `v4l2loopback` gives the same file list and `md5sums` as the host's build; `tree-sitter-cli`
  (the tag and digest checks, with no `gh`) gives the same files, except the date inside `changelog.Debian.gz`.

## Building a whole release (scripts/release-plan.py)

`scripts/release-plan.py --to stonking` prints what has to be built again for another release: every source that is registered in the repository of `--from`
(default `resolute`; its `-testing` suite goes to `<to>-testing`), in the order of `scripts/own-deps.py --order`, with the steps of its `build.sh`
(`fetch` and `build` where the header of the script names those verbs; `cosmic` builds one component at a time). What is only in `stable` is not built again.
`--run` runs the steps in the containers (`scripts/build-in-release.sh`), registers the debs without `-dbgsym` (`sgl-reprepro includedeb`) and appends a line per
source to `~/.cache/sgl-build/<to>/status.tsv`; a failure does not stop the run, a source that is already registered is skipped. `--only a,b` and `--level N` narrow it.
`sgl-workstation` is last.

**A machine whose repositories are empty** (a second machine, set up from this tree: the generated repositories are not kept) has nothing registered to start
from. `scripts/release-plan.py --from declared --to stonking --run` takes every source that a `packaging/*/own-build-deps` declares instead,
in the order of `scripts/own-deps.py --order --declared`. A directory whose `build.sh` says `Suite: stable` in its header goes to `stable` and is built in the
container of the machine's own release (`--stable-release`), so that a changelog written for that release keeps its plain `~smallgearlab<N>`
(`build-in-release.sh` leaves a changelog whose distribution is `stable` as it is in every release). `--skip` takes packaging directories as well as sources:
`--skip cosmic` leaves out COSMIC. What a machine never builds (a machine under WSL needs no desktop: COSMIC, the kernel modules, the devices, the
applications of the Windows side) is written down on that machine, outside this tree: `${XDG_CONFIG_HOME:-~/.config}/sgl-apt-packaging.d/*.conf`, one source or
packaging directory a line, `#` comments; the plan names what it leaves out for that reason (`skipped on this machine`). The Rust builds need `sgl-cargo` on the host (the `crates` step, `cargo install --path`
of the sgl-cargo repository) and `sgl-rust-<version>` installed from `stable`.

## Frozen releases

`resolute` (Ubuntu 26.04) is frozen since 2026-12-15, after the machine moved to 26.10 (`stonking`, `docs/release-upgrade.md`):

- Nothing is built or registered for it any more, with the exceptions that a machine still on 26.04 needs: `libssl4` 4.0.3 and `llvm-defaults` (taken over by
  the archive at the upgrade, `docs/release-upgrade.md`), `sgl-apt-serve`, `neovide` (patched, `docs/neovide-patched.md`) and `sgl-workstation` (its
  dependencies, which an upgrade checks). Its repository (`repos/small-gear-lab/resolute`, about 1.2 GB) stays as it was and is still served by
  `sgl-apt-serve`, so a machine that stays on 26.04 keeps working with the last versions. Those do not get updates.
- `stonking` is the release to build for. The recipes are written for `resolute` in their headers (suite, `debian/changelog`): `scripts/build-in-release.sh stonking <package>`
  runs them for `stonking` (the container rewrites the release in the changelog), from the live tree `~/.local/share/apt`, not from a worktree.
- The defaults of `scripts/release-plan.py` (`--from resolute`) and `scripts/own-deps.py` (`--release resolute`) are unchanged: `own-deps.py --check` still needs the
  `resolute` repository, because `packaging/llvm-defaults` is not built for `stonking` (Ubuntu 26.10 has LLVM 22 itself). For the next release, `release-plan.py --from stonking --to <next>`.
- The file `repos/small-gear-lab/resolute/FROZEN` marks the release as frozen. `own-deps.py --check` does not fail on what is missing from a frozen release (a source that is
  declared in `packaging/*/own-build-deps` but was never built for it, such as one that exists for `stonking` only). Freeze the next release the same way: add that file.
- Recipes that only served 26.04 are removed, as `packaging/openssl4` was (`libssl4` is in the 26.10 archive). To build its last version again for a machine
  still on 26.04, take the recipe from the history (`git checkout 0e6d478 -- packaging/openssl4`) into the tree for that build, without committing it.
  Its packages stay registered: the line `dropped: openssl (...)` of `repos/small-gear-lab/resolute/FROZEN` says so, and `own-deps.py --check` does not report
  a source named there as registered but not declared.

- The versions and the distribution of the top entry of every `debian/**/changelog` are rewritten for the release inside the container's copy (`~smallgearlab26.10.1`).
- **The Rust toolchain** (cosmic, rustls-ffi, storytold-*) is the package `sgl-rust-<major.minor>` of `RUST_VERSION` (`docs/sgl-rust.md`): `build-in-release.sh` installs it in the container when it starts
  (and `cargo-c` and `cmake` where `cargo-cinstall` is used). No rustup. The crates cargo downloads stay in `~/.cargo/registry` of the per-release home.
- A directory of several sources (`cosmic`) has `debian/<source>/control` each: the build dependencies are installed from the one that `build.sh`'s argument names, and
  `own-build-deps` is read for that source.
- `<release>-testing` is an apt source of the container only once it has packages (an empty suite has no Release file and apt stops on it).
- Not yet done for stonking: the level-by-level runs. Tried: `setupmeta`, `rbw`, `usbmuxd`, `ripgsed`, `cosmic-randr` (all built; `gitleaks` was taken out again, it must be
  built after `golang-defaults`).

## Suites

- `resolute` (Suite `stable`): normal. `apt upgrade` takes packages from here.
- `resolute-testing` (Suite `testing`): `NotAutomatic` + `ButAutomaticUpgrades`, so it is opt-in
  (`apt install pkg/resolute-testing`). It is empty since 2026-12-13, when everything in it was promoted to `resolute` (and `stonking-testing` to `stonking`): the patched `neovide`,
  the `storytold-*` applications, `pollo-cli` and `git`. A package on trial goes there first (`sgl-reprepro includedeb resolute-testing …`) and is promoted
  with `reprepro copy resolute resolute-testing <names>` and `reprepro remove resolute-testing <names>` once it has run for long enough (`sgl-reprepro list
  resolute-testing` shows the current list). The suite keeps its `Release` file when it is emptied, so `apt update` does not stop on it.

The names follow Ubuntu's own `resolute-updates` / `resolute-backports` style, because
reprepro allows only one Codename per distribution stanza.

## Everyday operations

Add or replace packages (signs without a prompt):

```
sgl-reprepro includedeb resolute path/to/*.deb
```

Other reprepro commands work the same way:

```
sgl-reprepro list resolute
sgl-reprepro export            # re-write and re-sign the indices
sgl-reprepro remove resolute kitty
```

Then `sudo apt update` and `apt-cache policy <pkg>`.

reprepro keeps one version per package per suite, so including a newer version
drops the older one from the repo.

## Signing key

- ed25519, sign only, no expiry, protected by a passphrase.
- Fingerprint `533D C1F8 54C1 1155 A03B  F31F 08EB 1DD2 05FF 1685`, uid `small-gear-lab apt repository`
  (the keygrip is in `~/.config/sgl-reprepro.conf`; `gpg --list-secret-keys --with-keygrip` shows it).
- The passphrase and the revocation certificate are kept in a password manager, never in this repository.
  Which entry to read is set in `~/.config/sgl-reprepro.conf`. The certificate is an attachment of the
  entry (`rbw` cannot read attachments; download it from the web vault).
- If the key is lost: make a new one, re-export `pubkeys/small-gear-lab.asc`, set `SignWith` in
  `repos/small-gear-lab/resolute/conf/distributions` (of every release) and the keygrip in `~/.config/sgl-reprepro.conf`, run
  `sgl-reprepro export`, and revoke the old key with its certificate. The passphrase can stay the same.
  Keep a backup of the secret key itself (`gpg --export-secret-keys`), not only of the passphrase.
- History: the key `35CC 622C …1E1D` was lost with the GnuPG home directory and replaced on 2026-11-18.
  It is revoked; the current `pubkeys/small-gear-lab.asc` holds only the new key.

How the unattended signing works:

1. `rbw` unlocks itself. Its pinentry is `~/.local/bin/pinentry-secret-tool`, which answers the
   master-password prompt from the desktop keyring (`secret-tool`).
   Any other prompt (e.g. a two-factor code) is passed on to a normal pinentry.
2. `rbw get <item> --field <field>` is piped into `gpg-preset-passphrase --preset <keygrip>`;
   item, field and keygrip come from `~/.config/sgl-reprepro.conf`.
3. reprepro signs. On exit the passphrase is forgotten again (`--forget`).

If `rbw` says it cannot find the entry or `rbw sync` fails with a missing `access_token`,
the login is stale: `rbw purge`, then `rbw login`.

## Version rules

- Our rebuilds carry the suffix `~smallgearlab<release>.<N>`: `<release>` is the Ubuntu release the deb is built for, written
  as Ubuntu writes it (`26.04`, `26.10`, `28.04`), and `<N>` counts the builds for that release, from 1. For example
  `0.51.1-1~smallgearlab26.04.1`. Where the packaging already used `+` (it has to sort above Ubuntu's `-4`, see
  `aria2-build.md`), the same with `+`: `1.37.0+debian-4+smallgearlab26.04.1`.
- **Why the release is in it.** A release upgrade keeps what is installed. If the build for 26.10 had the same version as
  the one built for 26.04, apt would see nothing to upgrade and leave the old binaries, linked against the old
  libraries, in place. With the release in the version, the build for the newer release always sorts higher
  (`26.10.1` > `26.04.9`: the numbers are compared, `10` > `04`), so `apt full-upgrade` after the switch of the source
  replaces every package that was built again. The same holds across years (`28.04.1` > `26.10.1`).
- Bump `<N>` whenever the content changes within a release. Re-including the same version with different content will
  not upgrade anything that is already installed.
- `~` sorts below nothing, so `0.51.1-1~smallgearlab26.04.1` is older than a future official `0.51.1-1`; the official
  package takes over by itself.
- **Exception: a vendor's `.deb` taken as it is** (`discord`, `obsidian`, `cloudflare-warp`, `docs/vendor-debs.md`) keeps the vendor's version, with no
  suffix, because the file is not changed.
- **When the upstream version is the one Ubuntu has** (`ninja-build 1.13.2`, `aria2 1.37.0+debian-4`), the suffix is `+smallgearlab<release>.<N>`: with `~` it would
  sort below Ubuntu's own package and apt would never take ours.
- **With `~`, the Debian revision must be 1 or more** (`1.13.1-1~smallgearlab26.04.1`, not `1.13.1-0~…`). Packages that link against a library depend on it as
  `(>= <upstream version>)`, and `1.13.1-0~smallgearlab…` is lower than `1.13.1` (`~` sorts before the end of the string), so nothing could be installed against it
  (`docs/ffmpeg-build.md`). Revisions that are not 0, or the suffix with `+`, do not have the problem.
- **Replacing a PPA's package that has more features than Ubuntu's** (`ffmpeg` with libfdk-aac): keep the PPA's epoch (`10:`), so that no package of Ubuntu replaces ours, whatever its revision,
  and the switch from the PPA is an ordinary upgrade. Where the PPA's version is higher than ours by its revision or epoch (`libfdk-aac2`, `libvmaf3`), the switch needs `--allow-downgrades` once.
- Do not put a hyphen in the suffix. The Debian revision is whatever follows the last hyphen.
- An `Architecture: all` deb whose dependencies do not change between releases (`v4l2loopback-dkms`, the fonts) can go
  into the next release's repository as it is, with its version unchanged. Build it again, with the new release in the
  version, only when its `Depends` has to change.
- **The packages registered before this rule** keep `~smallgearlab<N>` (`~smallgearlab2`, ...) until they are built
  again; the first build with the new rule sorts above them (`26` > `2`). Nothing is renamed ahead of time.
- In `debian/changelog` and in the arguments of the `build.sh` scripts, the `~smallgearlab<N>` becomes
  `~smallgearlab<release>.<N>`. It is written by hand for now; the scripts do not fill the release in themselves.

## apt priorities (why the pin file exists)

apt first keeps only the versions with the highest priority, then picks the newest of those.
Ubuntu Pro ESM is pinned at 510, the archive and this repo are at 500, so without the pin file
the older ESM kitty won over our newer one. The pin file lowers ESM to 500 for the kitty
packages only; `Package: *` is deliberately not used.

See also, one build note per package family: `kitty-build.md`, `curl-build.md`, `rustls-build.md`,
`mozc-build.md`, `neovim-build.md`, `neovide-patched.md`, `photocraft-build.md`, `onedrive-build.md` (the OneDrive client on Ubuntu's packaging), `chatwork-cli-build.md` (Chatwork CLI, a Rust build), `oxihead-build.md` (the header-rewriting proxy, a Rust build), `mcp-language-server-build.md` (a Go build), `gitleaks-build.md` (the secret scanner, a Go build), `libinput-gestures-build.md` (touchpad gestures, scripts), `golang-build.md` (the Go toolchain, from Debian's source), `ninja-build.md` (ninja, with `+` in the version), `rbw-build.md` (the Bitwarden client, kept at the latest), `ripgsed-build.md` (sed through update-alternatives, and the grep that takes the place of GNU grep), `taskforce-build.md` (the task manager, a Rust build), `gyazo-mcp-server-build.md`, `ios-webkit-debug-proxy-build.md`, `rclone-build.md`, `usbmuxd-build.md` (a pinned snapshot of master), `sgl-compat-names.md` (the names `bat` and `fd`), `sgl-build-env.md` (the development files kept for native builds), `sgl-rust.md` (the Rust toolchain at one version), `sgl-clamav-scan.md` (the ClamAV scans and timers), `git-build.md`, `mainline-build.md`, `ffmpeg-build.md`, `obs-studio-build.md`, `sgl-workstation.md` (the metapackage of what the machine needs), `vendor-debs.md` (discord and obsidian, the vendors' files as they are), `fcitx5-build.md` (the fcitx5 packages on Debian's packaging, without GTK2 and KDE), `v4l2loopback-build.md` (DKMS source of the virtual camera module, with its two config files), `aria2-build.md` (aria2 with
SOCKS5; its version uses `+smallgearlab<N>`, not `~`).

The patches of `cosmic-comp` and their switches (at run time and at build time) are in `cosmic-comp-patches.md`.

## Desktop entries (kitty)

Two launcher entries are named "kitty": the packaged `/usr/share/applications/kitty.desktop` and the
personal `~/.local/share/applications/kitty-custom.desktop` (pinned in the dock, with
`StartupWMClass=kitty`). To keep only one in the Dock search, `~/.local/share/applications/kitty.desktop`
is a copy of the packaged entry with `NoDisplay=true` added (a user-level file of the same name
replaces the system one completely; it is not merged). It does not follow later changes of the
packaged entry. Remove it to get the second icon back.

(`/usr/share/applications/kitty.desktop.bak` from 2024 is a stray backup, owned by no package and
ignored by launchers.)

## LLVM: Ubuntu's, since 2026-12-13

`clang`, `llvm`, `lld`, `lldb`, `clang-format`, `llvm-dev`, `libclang-dev` are Ubuntu's (21 on 26.04). Until then `packaging/llvm-defaults` (in git history) made the
unversioned names follow LLVM 24 from apt.llvm.org's development branch. Nothing needed 24 (COSMIC's `clang-sys` and ffmpeg's `clang` take any
version; checked), it was a wish for the newest, and Ubuntu 26.10 has no apt.llvm.org suite (`llvm-toolchain-stonking` does not exist) and ships LLVM 22.
Removed: the apt.llvm.org source, the 700 pin, the meta packages in `resolute-testing`, `clang-23` and `clang-24` with their libraries.
To go back: `git log -- packaging/llvm-defaults`, add `http://apt.llvm.org/resolute/` (`llvm-toolchain-resolute`) as a source, `build.sh 24 1`, include to `resolute-testing`, and the pin of 700 for the eight names.
Upstream tags: dev has only `llvmorg-<N>-init`; the first `llvmorg-<N>.1.0-rc1` appears when `release/<N>.x` is cut.

