# system/ — the files that live outside this tree

The repository itself (`repos/`, `packaging/`, `pubkeys/`) is only half of the setup. These are the other
half: scripts, one gpg-agent setting and the two apt files. They are copies; the working versions live
at the destinations below.

| Here | Goes to | What it is |
|---|---|---|
| `bin/sgl-reprepro` | `~/.local/bin/sgl-reprepro` | runs reprepro and signs without a prompt (passphrase from a password manager) |
| `bin/pinentry-secret-tool` | `~/.local/bin/pinentry-secret-tool` | pinentry for rbw: answers its master-password prompt from the desktop keyring |
| `sgl-reprepro.conf.example` | `~/.config/sgl-reprepro.conf` (mode 600) | which key and which password-manager entry to use; **not** in this repository |
| `gnupg/gpg-agent.conf` | `~/.gnupg/gpg-agent.conf` | `allow-preset-passphrase`, so that gpg-preset-passphrase can seed the cache |
| `apt/small-gear-lab.sources.in` | `/etc/apt/sources.list.d/small-gear-lab.sources` | the repository as an apt source, over http from `sgl-apt-serve` (`@HOME@` is replaced) |
| `apt/small-gear-lab-file.sources.in` | the same | the repository as a `file:` source: for a machine without `sgl-apt-serve` (`do-release-upgrade` switches it off) |
| `systemd/sgl-apt-serve@.service.d/wsl-hosts.conf` | `/etc/systemd/system/sgl-apt-serve@.service.d/` | under WSL only: puts the line of `apt.small-gear-lab.com` back into `/etc/hosts`, which WSL writes again at every start, before the server starts |
| (none: written on each machine) | `~/.config/sgl-apt-packaging.d/*.conf` | what this machine never builds (`scripts/release-plan.py`): one source or packaging directory a line; under WSL, the desktop (`docs/README.md`) |
| `apt/preferences.d/small-gear-lab` | `/etc/apt/preferences.d/small-gear-lab` | lowers Ubuntu ESM's pin for the kitty packages and rclone only, and keeps Synaptics' own evdi from being installed (ours repacks it with a patch) |

## Installing

```
install -m 755 system/bin/sgl-reprepro system/bin/pinentry-secret-tool ~/.local/bin/
install -m 600 system/sgl-reprepro.conf.example ~/.config/sgl-reprepro.conf   # then edit it
cat system/gnupg/gpg-agent.conf >> ~/.gnupg/gpg-agent.conf && gpgconf --kill gpg-agent
# the server is a package of this repository (https://github.com/small-gear-lab/apt-serve): install it from the file: source first, then switch to http
sed "s|@HOME@|$HOME|g" system/apt/small-gear-lab-file.sources.in | sudo tee /etc/apt/sources.list.d/small-gear-lab.sources
sudo apt-get update && sudo apt-get install sgl-apt-serve
echo '127.0.0.80 apt.small-gear-lab.com' | sudo tee -a /etc/hosts     # the name that only this machine resolves
# under WSL (/etc/hosts is made again at every start): the drop-in that puts the line back
sudo install -D -m 644 system/systemd/sgl-apt-serve@.service.d/wsl-hosts.conf /etc/systemd/system/sgl-apt-serve@.service.d/wsl-hosts.conf
sudo systemctl enable --now sgl-apt-serve@$USER                       # serves ~/.local/share/apt/repos/small-gear-lab on 127.0.0.1:8199
                                                                      # and sends port 80 of 127.0.0.80 to it (nftables): port 80 is not taken
sed "s|@HOME@|$HOME|g" system/apt/small-gear-lab.sources.in | sudo tee /etc/apt/sources.list.d/small-gear-lab.sources
sudo apt-get update
sudo install -m 644 system/apt/preferences.d/small-gear-lab /etc/apt/preferences.d/
rbw config set pinentry ~/.local/bin/pinentry-secret-tool
```

With the `file:` source (`small-gear-lab-file.sources.in`) instead, apt reads the repository as the `_apt` user, which must be able to walk down to it
(not needed over http: the server runs as you):

```
setfacl -m u:_apt:--x ~ ~/.local ~/.local/share
```

## What is deliberately not here

- The signing key (it stays in `~/.gnupg`) and its passphrase (it stays in the password manager).
- The values in `~/.config/sgl-reprepro.conf`: the keygrip and the name of the password-manager entry.
- The generated repository (`repos/*/db`, `dists`, `pool`): rebuild it from `packaging/*/build.sh`.
