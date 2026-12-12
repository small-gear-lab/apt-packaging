# rbw packaging

`rbw` of https://github.com/doy/rbw (Rust, MIT): the command line client of Bitwarden / Vaultwarden. The signing of this repository depends on it:
`sgl-reprepro` reads the passphrase of the signing key with `rbw get` (see `README.md`, "Signing key").

| Suite | Version | What |
|---|---|---|
| `resolute` (priority 500) | `1.15.0-1~smallgearlab26.04.1` | `rbw`: `/usr/bin/rbw`, `/usr/bin/rbw-agent`, completions for bash, zsh and fish |

## Why the latest

Ubuntu 26.04 has `rbw 1.13.2`. The releases after it change behaviour and fix real problems (master password re-prompts triggered on unrelated entries,
TOTP entries with weak keys, `rbw unlocked` checking the version of the agent), and a client of a password manager has to follow the server
API of Bitwarden. So `rbw` is the one `cargo` tool that is built here and watched (`upstream-watch`); `eza`, `ripgrep` and `du-dust`
are Ubuntu's packages (a version behind is no problem for them).

## Build

```
scripts/build-in-release.sh resolute rbw                      # ~/.cache/rbw-dl/build/
sgl-reprepro includedeb resolute <the deb>
sudo apt-get install rbw && rbw stop-agent                    # the next call starts the agent of the new binary
```

The tag of this upstream is `1.15.0` (no `v`). Built with the Rust of Ubuntu and the crates of `Cargo.lock` (`--locked`), default features.
`Depends: pinentry-curses | pinentry`, as Ubuntu's package; the pinentry that is used is the one of `rbw config` (here
`~/.local/bin/pinentry-secret-tool`). No man page (Ubuntu's has one).

## Things to know

- `rbw` is in `/usr/bin` now. The copy of `cargo install` in `~/.cargo/bin` came first on `PATH`, and a script with a minimal environment did not find
  it (`sgl-reprepro` failed with `rbw: command not found` until `~/.cargo/bin` was added); now it needs no addition.
- After an upgrade the old agent keeps running with the old code: `rbw stop-agent`. It is started again by the next `rbw` call and unlocks
  through the pinentry.
