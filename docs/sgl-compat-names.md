# sgl-compat-names: `bat` and `fd` for Ubuntu's packages

Ubuntu installs `bat` as `/usr/bin/batcat` and `fd-find` as `/usr/bin/fdfind` (Debian renamed them: `bacula-console-qt` and `fdclone` ship programs of
the names `bat` and `fd`). The tools had been installed with `cargo install` under their own names; to use the packages of Ubuntu (a version behind:
`bat` 0.25.0 and `fd` 10.3.0 against 0.26.1 and 10.5.0; not worth building) and still type `bat` and `fd`, this package adds the names.

| Suite | Version | What |
|---|---|---|
| `stable` | `1.0~smallgearlab1` | `Architecture: all`; `Depends: bat, fd-find`; `Conflicts: fdclone, bacula-console-qt` |

It holds symbolic links (`/usr/bin/bat -> batcat`, `/usr/bin/fd -> fdfind`, the two man pages) and one small bash completion file for `bat` (the completion of
Ubuntu's `bat` registers `batcat` only; the one of `fd-find` registers `fd`). Nothing of the two packages is changed or replaced.

## zsh

The completion of `bat` of Ubuntu is `_batcat` (`#compdef batcat`), so zsh does not complete `bat` on its own: the dotfiles have
`compdef _batcat bat` next to `compdef _chatwork cw` (`~/.zsh.d/.zshrc`). `fd` needs nothing (its completion is `#compdef fd`).

## Things that came with the switch

- `bat` refuses to start when the cache in `~/.cache/bat` was made by a newer version: `bat cache --build` makes it again from `~/.config/bat/`
  (the custom theme and syntax of the user). It is derived data.
- `fd --version` prints `fdfind 10.3.0`: the program names itself after the file it is started by, which is a link to `fdfind`.

## Build

```
packaging/sgl-compat-names/build.sh                          # -> ~/.cache/sgl-compat-names-dl/out/
SGL_REPREPRO_RELEASE=stable sgl-reprepro includedeb stable ~/.cache/sgl-compat-names-dl/out/sgl-compat-names_*.deb
```
