# Upgrading the machine to the next Ubuntu release

What `do-release-upgrade` does to this repository, how the repository stays on while it runs, and how to rehearse the upgrade without touching the
machine. Written for 26.04 (`resolute`) to 26.10 (`stonking`); the same holds for the next release.

## What the upgrader does to our source

Read from the code of ubuntu-release-upgrader (`DistUpgrade/DistUpgradeController.py`, `utils.py`) and from the log of an earlier upgrade
(`/var/log/dist-upgrade/main.log`):

- A source that is not Ubuntu's is switched off (`was disabled (unknown mirror)`), and written back as `Enabled: no`.
- With `--allow-third-party` it is kept. Its suites are moved to the next release (`resolute` to `stonking`); a suite that is not one of Ubuntu's
  (`resolute-testing`, `stable`) is dropped, and an entry with no suite left is switched off (`unknown dist`).
- Then `<URI>/dists/<new suite>/Release` must be downloadable. The check (`url_downloadable`) knows only http, https and ftp: **a `file:` source is
  always switched off**, even when the files are there. It moves the suites, not the URI: **the URI must not name the release**.

So the repository is served over http, from a URI that has no release in it: `http://apt.small-gear-lab.com/`, which `sgl-apt-serve` answers (on 127.0.0.1:8199;
a rule of nftables, put in by its unit, sends port 80 of 127.0.0.80 to it, so that no port 80 of the machine is taken) (`/dists/<suite>` from the repository that has the suite, `/pool/...` from the first one that has the file), and which `/etc/hosts` of the machine
points at 127.0.0.80. Moving to a real server later changes the `URIs:` line and nothing else. (What goes on such a server is another matter: the
repositories hold repacks of software that may not be redistributed.)

## The way

1. The service, the name and the source: `system/README.md`. `sgl-apt-serve --check` must say `0 collisions`: two repositories must not have the same
   `pool/` path with different content (a package that is in both `resolute` and `stonking` with a version that has no release in it is a `stable` package
   by the rules above, or it gets the release in its version).
2. `Prompt=normal` in `/etc/update-manager/release-upgrades` (`lts` only offers the next LTS).
3. On a text console, in `tmux`, with the language set to English (the Linux console cannot show Japanese,
   whatever the font: a console font holds 512 glyphs at most and no wide characters):
   `sudo env LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8 LANGUAGE=en_US:en do-release-upgrade --allow-third-party`.
   Keep a root shell and `tail -f /var/log/dist-upgrade/main.log` in a second pane.
   Before it: every update installed (otherwise it stops at once: `Please install all available updates`), and **the Ubuntu Pro ESM sources switched
   off** (`Enabled: no` in `ubuntu-esm-apps.sources` and `ubuntu-esm-infra.sources`): there is no ESM for an interim release, and with
   `--allow-third-party` the upgrader moves them to `<new suite>-security`, which is not checked, so `apt update` fails with 404 and the upgrade stops.
   The questions, in order: the announcement (`Continue [yN]`: y and Enter), `Foreign Packages Installed ... Do you want to continue the upgrade
   anyway?` (the packages that are not from Ubuntu: ours and the third-party ones, no count in the text; y), `Calculating the changes`, and
   **`Do you want to start the upgrade?`** (`Continue [yN]  Details [d]`: `d` opens a pager, `q` closes it). It runs in a GNU screen window; when it has
   ended, `x` closes the window. Answer `n` there to rehearse with the real upgrader: it restores the sources and the machine is as before.
4. Afterwards: the `stable` entry and the other sources that the upgrader switched off (`*.sources.distUpgrade`), the `resolute-testing` suite
   (now `stonking-testing`), and the third-party sources whose suite has no new release yet (keep the old suite name: a suite is only a name).

## A machine under WSL

The same way, with what WSL changes:

- **The terminal is Windows Terminal** (`wsl.exe`), not a console and not kitty: kitty runs on WSLg (Weston, Xwayland, fcitx5), which the upgrade
  replaces under it. Windows Terminal shows Japanese, so the locale is not fixed to English (step 3 does that only because the Linux console
  cannot show Japanese at all): `sudo do-release-upgrade --allow-third-party`. The upgrader runs in its own GNU screen window: after a lost connection,
  `sudo screen -r` takes it back.
- **A copy of the whole distribution first**: in PowerShell, `wsl --shutdown`, then `wsl --export Ubuntu <file>.tar`. `wsl --import` brings it back.
- **No end of the instance during the upgrade**: no `wsl --shutdown`, no closing of the last Windows Terminal window (WSL stops an instance that no
  terminal uses), no restart or sleep of Windows.
- Before it, besides step 3: every update installed (`sudo apt full-upgrade`; not while a container build runs, because an update of `docker-ce` or
  `containerd.io` restarts dockerd), and `sgl-apt-serve@<user>` active with `http://apt.small-gear-lab.com/dists/<new suite>/InRelease` answering.
  There is no Ubuntu Pro to switch off: the machine is detached (`pro detach`) and the ESM sources are removed.
- **No restart from the inside**: answer `N` to the restart at the end, then `wsl --shutdown` in PowerShell and open the distribution again. The
  line of `apt.small-gear-lab.com` comes back into `/etc/hosts` by the drop-in of `sgl-apt-serve@.service` (`system/README.md`).
- Afterwards, step 4 (the `stable` entry and `<new suite>-testing`: `system/apt/small-gear-lab.sources.in` with the new codename), a look at the suite of
  `docker.sources` (the upgrader moves it; Docker has had a `stonking` suite since before the release), and
  `sudo apt install sgl-workstation-wsl sgl-workstation`, which names what the new release does not have.

## Rehearsal, without touching the machine

The plan of the upgrade is a function of the dpkg state, the sources and the resolver. All three can be copied into a container of the old release:

- the container: the build image of the old release (`sgl-build:<codename>`), as root;
- the state: `/var/lib/dpkg/status` and `/var/lib/apt/extended_states` of the machine (the auto marks matter), `/etc/apt/preferences.d`;
- the sources: Ubuntu's of the new release, and ours as the upgrader leaves them (`URIs: http://127.0.0.1:<port>/`, `Suites: <new codename>`; `stable`
  switched off; third-party sources not there), with `sgl-apt-serve --port <port>` running and `docker run --network host`;
- the resolver: **the one of the upgrader**, not `apt`. `apt` has `APT::Solver "3.0"` as its default since 26.04 and holds back far more
  (`dbus`, `opencv`, ... in the rehearsal) than the upgrader does: the upgrader calls `apt.Cache.upgrade(dist_upgrade=True)` of python-apt, where
  `APT::Solver` is empty and the classic resolver runs. Run that, and `apt-get -s full-upgrade --solver internal`, and look at what is removed and kept back.

## What the rehearsal of 26.04 to 26.10 found

- A package of ours that is built for a release and has a version without that release in it cannot live in the repositories of two releases.
- Something that is installed from Ubuntu ESM (`~esm1`) has a higher version than the archive of the next release: apt calls the switch a downgrade, and
  keeps back what depends on it (`libopenimageio2.5` held `blender` back). Remove what you do not use before the upgrade.
- The unversioned LLVM names (`clang`, `lldb`, `libomp-dev`, ...) are tied to the default LLVM of the release (21 on 26.04, 22 on 26.10), and the versioned
  packages of two LLVMs do not live together (`libomp-22-dev` conflicts with `libomp-21-dev`). `packaging/llvm-defaults` makes the unversioned names follow
  LLVM 22 on 26.04, with a version below Ubuntu's of 26.10, so that the release upgrade takes them over.
- The same trick for a library that Ubuntu ships in the next release: `libssl4 4.0.3-1ubuntu1~smallgearlab26.04.1` is below the archive's
  `4.0.3-1ubuntu1`, which replaces it.
- A shared `target` directory is shared with everything below it: `target/xdgen` of COSMIC put the `.desktop` files of five components into the deb of
  `cosmic-settings`. `scripts/pool-overlap.sh` lists the paths that two packages of a release ship; `sgl-apt-serve --check` the ones that two releases have.
- Files of ours against files of the new release: compare the file lists of our debs with the `Contents-amd64.gz` of the new release (`stonking`,
  `stonking-updates`); a path in both without `Replaces`/`Conflicts` is a problem only if both packages end up installed.
