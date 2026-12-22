# oxihead packaging

The proxy of https://github.com/small-gear-lab/oxihead (Rust), as `oxihead`: `/usr/bin/oxihead`, and the README and an example configuration under
`/usr/share/doc/oxihead/` (`examples/config.example.toml`). It rewrites the request headers of the hosts that have a rule (HTTP/1.1, HTTP/2 and
HTTP/3), serves a PAC file for browsers and limits its own CA with name constraints. It runs in two ways, and the package carries both:

| | Unit | Besides |
|---|---|---|
| a service of a user | `/usr/lib/systemd/user/oxihead.service` | the configuration and the CA are in the home directory of the user |
| a transparent proxy for the whole machine | `/usr/lib/systemd/system/oxihead.service` | the user `oxihead` (`/usr/lib/sysusers.d/oxihead.conf`) and the nftables redirect of TCP 443 (`/usr/share/oxihead/redirect.nft`); the configuration is `/etc/oxihead/config.toml`, the CA is in `/var/lib/oxihead` |

The unit of the system is upstream's `contrib/transparent/oxihead.service` with two paths changed (the binary in `/usr/bin`, the redirect in
`/usr/share/oxihead`): `debian/rules` does it with `sed` and the build fails when upstream's text is no longer there. The package replaces a copy built by hand
with `cargo install` into `~/.local/bin`, or installed into `/usr/local/bin`.

| Suite | Version | What |
|---|---|---|
| `stonking` (priority 500) | `0.1.0+git20261222.bdce2da-1~smallgearlab26.10.1` | `oxihead`. `apt upgrade` takes it. |

## Version

Upstream has no tags. The version is Cargo.toml's (`0.1.0`), `+git`, the date of the snapshot and the short commit id (the same rule as
`chatwork-cli`, see `chatwork-cli-build.md`). The commit is pinned in `build.sh` (`default_version`, the full id), and the tarball of GitHub must
embed that id (`build.sh fetch` checks it). For a new snapshot: change it in `build.sh`, and put the date and the short id into `debian/changelog`.

## Build

```
~/.local/share/apt/packaging/oxihead/build.sh fetch      # the tarball, its check, `cargo vendor` of every crate (network)
~/.local/share/apt/packaging/oxihead/build.sh crates     # on the host: the packages sgl-crate-* that stonking-crates has not, registered
scripts/build-in-release.sh stonking oxihead build       # in the container: offline, the crates from the packages
sgl-reprepro includedeb stonking ~/.cache/sgl-build/stonking/home/.cache/oxihead-dl/build/oxihead_*_amd64.deb   # not the -dbgsym one
sudo apt-get update && sudo apt-get install oxihead
```

Built with the Rust of Ubuntu (`rustc` 1.97.1 in the container of 26.10, from `/usr/bin`). Cargo.lock has 192 crates. The first snapshot (`fb22251`) made 38 of them
(154 were in `stonking-crates` already, the packages of the other Rust programs here); the next one (`bdce2da`) needed none: `socket2`, its new direct dependency,
was in the lock already as one of tokio's.

Note: `oxihead --check` **creates a CA** when there is none at the place its configuration names (`--print-ca` too). Looking at a freshly built binary with a
configuration that is in use can leave a stray CA in the directory of that configuration; use `--help`, which runs nothing.

## What the package does not do

- **Nothing is enabled or started at install.** The unit is a unit of the user (`/usr/lib/systemd/user`). By default `dh_installsystemduser` puts
  `deb-systemd-helper --user enable` into the `postinst`, which turns the unit on for every user of the machine (a symlink in
  `/etc/systemd/user/default.target.wants/`): a user with no configuration would have a service that fails and restarts every five seconds, and a proxy
  that decrypts HTTPS would be on without anyone having asked. `debian/rules` runs it with `--no-enable`. The first build (`26.10.1`) did enable it: a machine
  that installed that one has the symlink, and `sudo deb-systemd-helper --user disable oxihead.service` removes it. Each user turns the unit on:
  `systemctl --user enable --now oxihead`.
- **The system unit is put in place and left alone.** It takes every HTTPS connection of the machine (nftables sends TCP 443 to it for as long as it runs), so
  `debian/rules` runs `dh_installsystemd --no-enable --no-start --no-stop-on-upgrade`: `--no-enable` alone does *not* stop the start (the manual says so), `--no-start`
  does, and without `--no-stop-on-upgrade` an upgrade would stop a running proxy and not start it again. The one thing a package does is in `debian/oxihead.postinst`:
  after an **upgrade** it restarts the unit, but only if it is active (`deb-systemd-invoke restart`, so `policy-rc.d` is respected). A plain restart snippet would also
  start a service that nobody enabled. Removing the package stops the unit (`prerm remove`), which also takes the redirect away.
- **The user `oxihead` is made at install** (`dh_installsysusers`, which is not in the sequence of compat 13: `execute_after_dh_installsystemd` calls it). It is a system
  account with no login. `systemd-sysusers` is idempotent, so a machine that has the user from a hand-made `/etc/sysusers.d/oxihead.conf` keeps it as it is.
- **It never creates or touches a configuration or a CA.** For a user they are `~/.config/oxihead/config.toml` and `~/.local/share/oxihead/`, for the system service
  `/etc/oxihead/config.toml` and `/var/lib/oxihead/` (`ca.pem`, and `ca.key`, which is mode 0600 and the secret of the whole thing; the `ca_domains` of the configuration
  limit what it can sign). Removing the package leaves them, as it should. The redirect sends TCP 443 to `:29188`, so the configuration needs `listen_tls` on 29188
  (and `ca_dir = "/var/lib/oxihead"`; the README says it).

## Moving from the hand-built copy

The program was called `hdr-proxy` before the first release; a machine that ran that one has to move its directories and its unit:

```
systemctl --user disable --now hdr-proxy                      # and delete ~/.config/systemd/user/hdr-proxy.service
mv ~/.config/hdr-proxy ~/.config/oxihead
mv ~/.local/share/hdr-proxy ~/.local/share/oxihead            # the CA keeps working: nothing in it names the program
cargo uninstall --root ~/.local hdr-proxy                     # the copy in ~/.local/bin
sudo apt-get install oxihead && systemctl --user enable --now oxihead
```

A browser that was pointed at the PAC of the old setup (a policy file, `/etc/opt/chrome/policies/managed/`) keeps working if the address does not change.
The CA stays trusted where it was (the NSS database of Chrome and Edge, under whatever nickname it was added with).

## Moving a hand-installed transparent setup to the package

The README of upstream says to install the transparent mode by hand: the binary in `/usr/local/bin`, `oxihead.service` in `/etc/systemd/system`, the sysusers line in
`/etc/sysusers.d`, and `redirect.nft` in `/etc/oxihead`. Installing the package does **not** change what runs: a unit in `/etc/systemd/system` wins over the one of the
package, and it still starts `/usr/local/bin/oxihead`. Switching is a choice of the administrator, in this order (the configuration `/etc/oxihead/config.toml` and the CA
in `/var/lib/oxihead` stay as they are):

```
sudo apt-get install oxihead
sudo systemctl disable --now oxihead                                          # the redirect goes away with the service
sudo rm /etc/systemd/system/oxihead.service /etc/sysusers.d/oxihead.conf /usr/local/bin/oxihead /etc/oxihead/redirect.nft
sudo systemctl daemon-reload
sudo systemctl enable --now oxihead                                           # now the unit of the package, /usr/bin/oxihead, /usr/share/oxihead/redirect.nft
systemctl cat oxihead | head -3                                               # first line: # /usr/lib/systemd/system/oxihead.service
```

While the service is down, nothing is redirected: HTTPS goes out directly (and a host that needs the header gets a 401), for a few seconds.

Done on one machine on 2026-12-22, with these checks first, and nothing was changed unless all of them held: the unit of `/etc` equals the one of the package once its two paths
are turned back, `/etc/oxihead/redirect.nft` and `/etc/sysusers.d/oxihead.conf` equal the packaged files byte for byte. The four files that go away were copied first
(`cmp` against the originals), and a start that did not come up would have put them back. The service was down for about two seconds; the unit, the binary and the
enable link are the package's now; the CA in `/var/lib/oxihead` has the same fingerprint (the configuration names it, and the journal has no `created a new CA`).

## Depends

`libc6 (>= 2.34)` and `libgcc-s1 (>= 4.2)`: the highest symbol version the binary uses is `GLIBC_2.34` (checked with `objdump -T`), which is what `dpkg-shlibdeps`
takes. `systemd | systemd-standalone-sysusers | systemd-sysusers` comes from `dh_installsysusers` (the postinst runs `systemd-sysusers`). `Recommends: nftables`: the
system unit runs `nft`. `Suggests: libnss3-tools`: `certutil` is how Chrome and Edge are told to trust the CA (the README says how).

## Not done

No manual page (lintian: `no-manual-page`; the README is the documentation). The package is in `sgl-workstation-common` (no mark in `depends`: every kind of machine can
use it). The unit and the sysusers line were tried in a clean container of 26.10 without systemd (the user is made, nothing is enabled), not on a clean machine with
systemd: that a fresh install does not start the unit is read from the generated scripts, not seen. What was seen, on a machine whose transparent proxy was installed by
hand and running: upgrading from `26.10.2` restarted the active service once (stopped and started within the same second, the redirect back at once), the unit in
`/etc/systemd/system` still won (`systemctl cat` names it), `ExecStart` stayed `/usr/local/bin/oxihead`, the user `oxihead` kept its uid, and the symlink of the
enable that the administrator had made was not touched.
