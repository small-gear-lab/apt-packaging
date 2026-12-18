# oxihead packaging

The proxy of https://github.com/small-gear-lab/oxihead (Rust), as `oxihead`: `/usr/bin/oxihead`, the systemd **user** unit
`/usr/lib/systemd/user/oxihead.service`, and the README and an example configuration under `/usr/share/doc/oxihead/`
(`examples/config.example.toml`). It rewrites the request headers of the hosts that have a rule (HTTP/1.1, HTTP/2 and HTTP/3),
serves a PAC file for browsers and limits its own CA with name constraints. It replaces a copy built by hand with
`cargo install` into `~/.local/bin`.

| Suite | Version | What |
|---|---|---|
| `stonking` (priority 500) | `0.1.0+git20261218.fb22251-1~smallgearlab26.10.2` | `oxihead`. `apt upgrade` takes it. |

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

Built with the Rust of Ubuntu (`rustc` 1.97.1 in the container of 26.10, from `/usr/bin`). Cargo.lock has 192 crates: 154 were in `stonking-crates` already
(the packages of the other Rust programs here), 38 were made for this one.

## What the package does not do

- **Nothing is enabled or started at install.** The unit is a unit of the user (`/usr/lib/systemd/user`). By default `dh_installsystemduser` puts
  `deb-systemd-helper --user enable` into the `postinst`, which turns the unit on for every user of the machine (a symlink in
  `/etc/systemd/user/default.target.wants/`): a user with no configuration would have a service that fails and restarts every five seconds, and a proxy
  that decrypts HTTPS would be on without anyone having asked. `debian/rules` runs it with `--no-enable`. The first build (`26.10.1`) did enable it: a machine
  that installed that one has the symlink, and `sudo deb-systemd-helper --user disable oxihead.service` removes it. Each user turns the unit on:
  `systemctl --user enable --now oxihead`.
- **It never creates or touches the configuration and the CA of a user.** They are `~/.config/oxihead/config.toml` and `~/.local/share/oxihead/`
  (`ca.pem`, and `ca.key`, which is mode 0600 and the secret of the whole thing; the `ca_domains` of the configuration limit what it can sign).
  Removing the package leaves them, as it should.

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

## Depends

`libc6 (>= 2.34)` and `libgcc-s1 (>= 4.2)`: the highest symbol version the binary uses is `GLIBC_2.34` (checked with `objdump -T`), which is what `dpkg-shlibdeps`
takes. `Suggests: libnss3-tools`: `certutil` is how Chrome and Edge are told to trust the CA (the README says how).

## Not done

No manual page (lintian: `no-manual-page`; the README is the documentation). The package is not in `sgl-workstation`'s `depends`.
