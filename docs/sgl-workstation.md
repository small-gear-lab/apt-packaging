# sgl-workstation: what this machine needs, as one package

A metapackage of the repository of each release (`Architecture: all`, no files but its documentation). Its `Depends` are the packages
of our repositories and of Ubuntu that the machine is set up with; its `Recommends` the ones from vendors and PPAs. Two lists, in
`packaging/sgl-workstation/`: `depends` and `recommends` (one name a line, `#` comments, grouped). They are also installed in
`/usr/share/doc/sgl-workstation/`.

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
packaging/sgl-workstation/build.sh                                  # -> ~/.cache/sgl-workstation-dl/out/
sgl-reprepro includedeb resolute ~/.cache/sgl-workstation-dl/out/sgl-workstation_*.deb
scripts/build-in-release.sh stonking sgl-workstation               # for another release: 1.0~smallgearlab26.10.1
```

Before a new release: build it there, then `apt-get -s install sgl-workstation` in the container of the release lists every name
that the release does not have.
