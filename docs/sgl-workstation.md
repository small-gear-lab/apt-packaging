# sgl-workstation: what this machine needs, as one package

Metapackages of the repository of each release (`Architecture: all`, no files but their documentation). Their `Depends` are the packages
of our repositories and of Ubuntu that the machine is set up with; their `Recommends` the ones from vendors and PPAs. Two lists, in
`packaging/sgl-workstation/`: `depends` and `recommends` (one name a line, `#` comments, grouped). They are also installed in
`/usr/share/doc/sgl-workstation-common/`.

## Desktop or WSL

Since 1.21 one source makes four packages, by the mark after a name in the lists:

| Package | Depends on |
|---|---|
| `sgl-workstation-common` | the names with no mark: what every kind of machine needs (the command line tools, development files, LLVM, curl, fonts, the input method, kitty, neovim, neovide) |
| `sgl-workstation-desktop` | `-common` and the names marked `[desktop]`: what only Ubuntu on its own hardware needs (COSMIC, `v4l2loopback-dkms`, `mainline`, `libinput-gestures`, OBS, PipeWire, the iOS device tools, `discord`, `obsidian`, `vlc`, `wireshark`, `onedrive`; in `Recommends` the desktop applications of vendors, which run on the Windows side under WSL) |
| `sgl-workstation-wsl` | `-common` and the names marked `[wsl]`: what only Ubuntu under WSL needs (none yet) |
| `sgl-workstation` | `sgl-workstation-desktop \| sgl-workstation-wsl`: the choice of the kind of machine |

- `-desktop` and `-wsl` conflict, and every package depends on the others in exactly its own version.
- **A desktop** keeps installing `sgl-workstation`: apt takes the first alternative, so the upgrade from 1.20 and before (one package with every
  name) brings in `-desktop` by itself and nothing is removed.
- **WSL** names the variant: `sudo apt install sgl-workstation-wsl sgl-workstation`. With `-wsl` installed, the alternative is met and apt
  does not try `-desktop`.
- A name is in the lists once, with one mark at most; `build.sh` stops on a name given twice or a mark it does not know.

## What it is for

- **The list of what to carry over.** At the upgrade to 26.04, 35 packages that had been installed by hand were dropped without a
  word (17 development libraries, 8 applications and tools; section 8 of the notes of that upgrade). With this package the list is
  one file; after a release upgrade, `apt install sgl-workstation` brings back what is missing, and a name that the new release
  does not have makes the install fail, which says what has to be dealt with.
- **Nothing is lost to `autoremove`**: what it depends on is no longer an orphan.
- **Why `Recommends` for vendors and PPAs**: their repositories are not there on a new release until they are enabled, and one
  missing name in `Depends` would make the whole metapackage uninstallable. The packages installed by hand from `.deb` files
  (`discord`, `slack-desktop`, ...) cannot be named at all; they are in a comment at the end of `recommends`.
- **No company code in it**: only the names of public packages. The tools that are tied to the company stay out of every package.

## Version and build

The version is the one of the first entry of `debian/changelog`: `<list version>~smallgearlab<release>.<N>`. When a list changes,
raise the list version (`1.0` to `1.1`) there. Built for each release, in its repository (not in `stable`: it depends on packages
of the release's repository):

```
packaging/sgl-workstation/build.sh                                  # -> ~/.cache/sgl-workstation-dl/out/ (the four debs)
sgl-reprepro includedeb resolute ~/.cache/sgl-workstation-dl/out/sgl-workstation*.deb
scripts/build-in-release.sh stonking sgl-workstation               # for another release: 1.21~smallgearlab26.10.1
```

Before a new release: build it there, then `apt-get -s install sgl-workstation` (and `apt-get -s install sgl-workstation-wsl sgl-workstation`)
in the container of the release lists every name that the release does not have.
