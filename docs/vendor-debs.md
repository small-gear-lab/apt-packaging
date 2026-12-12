# Vendors' .deb files, taken as they are: discord and obsidian

Two applications whose vendors publish a `.deb` and no apt repository: Discord and Obsidian. They used to be installed by hand and
had fallen behind (Discord 1.0.150 against 1.0.174, Obsidian 1.12.7 against 1.15.1, with nothing watching them). Now a recipe in
`packaging/<name>/` fetches the newest `.deb` straight from the vendor, checks it, and the file goes into the `stable`
repository byte for byte, so that `apt upgrade` and `upstream-watch` follow them like the rest.

| Package | Where the recipe gets it | What it checks |
|---|---|---|
| `obsidian` | the releases of github.com/obsidianmd/obsidian-releases (`obsidian_<v>_amd64.deb`) | `Package` and `Version` of the deb, and its sha256 against the digest GitHub reports for the asset |
| `discord` | `discord.com/api/download?platform=linux&format=deb`, which redirects to the versioned file | `Package` and `Version` of the deb; the vendor publishes no digest |

Slack was in the plan and was dropped: it is not used.

## How it works

```
packaging/obsidian/build.sh [version]     # no argument: the newest; -> ~/.cache/obsidian-dl/out/
SGL_REPREPRO_RELEASE=stable sgl-reprepro includedeb stable ~/.cache/obsidian-dl/out/obsidian_*.deb
sudo apt-get update && sudo apt-get install --only-upgrade obsidian
```

`scripts/lib/vendor-deb.sh` does the checks. Where the vendor publishes no digest, the sha256 is recorded in the `SHA256SUMS` of the
recipe the first time a version is seen (trust on first use) and compared with the recorded one afterwards, so that a version cannot
change under us unnoticed. Nothing is rebuilt or repacked.

## Exceptions to the rules of the repository

- **Version**: the vendor's own (`1.0.174`, `1.15.1`), without `~smallgearlab`: adding a suffix means changing the deb. When a
  vendor does publish an apt repository of its own, both are at priority 500 with the same version, which does no harm.
- **`stable`**: the deb is the same file whichever release it is for. Its `Depends` (`libgtk-3-0`, `libasound2`, `libnss3`, ...) are
  names that Ubuntu keeps through the `t64` renaming by `Provides`; whether a future release can satisfy them is known only by
  trying: `apt-get -s install` in the container of that release (`scripts/build-in-release.sh`) before the move.
- **Not for publication**: these are the vendors' binaries. The repository is read only by this machine (`file:`) and `pool/` is not
  in git. If the repository is ever put on the network, leave these two out.
