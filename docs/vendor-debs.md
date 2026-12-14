# Vendors' .deb files, taken as they are: discord, obsidian and cloudflare-warp

Two applications whose vendors publish a `.deb` and no apt repository: Discord and Obsidian. They used to be installed by hand and
had fallen behind (Discord 1.0.150 against 1.0.174, Obsidian 1.12.7 against 1.15.1, with nothing watching them). Now a recipe in
`packaging/<name>/` fetches the newest `.deb` straight from the vendor, checks it, and the file goes into the `stable`
repository byte for byte, so that `apt upgrade` and `upstream-watch` follow them like the rest.

| Package | Where the recipe gets it | What it checks |
|---|---|---|
| `obsidian` | the releases of github.com/obsidianmd/obsidian-releases (`obsidian_<v>_amd64.deb`) | `Package` and `Version` of the deb, and its sha256 against the digest GitHub reports for the asset |
| `discord` | `discord.com/api/download?platform=linux&format=deb`, which redirects to the versioned file | `Package` and `Version` of the deb; the vendor publishes no digest |
| `cloudflare-warp` | the apt repository of Cloudflare (`pkg.cloudflareclient.com`, suite `resolute`) | `InRelease` against the key of Cloudflare, the sha256 of `Packages` against `InRelease`, the sha256 and the size of the deb against `Packages` |

Slack was in the plan and was dropped: it is not used.

Cloudflare WARP is the odd one: the vendor does publish an apt repository, but with one suite per release and none for a release
it has not made yet (`stonking` is a 404; only `resolute` and `noble` exist). The release upgrade left the source at `resolute`, and its
`InRelease` has an `ETag` and no `Last-Modified`, which is what apt asks for, so apt downloaded it again at every `apt update`.
The recipe takes the deb from that repository and checks the whole chain the way apt does (signature of `InRelease`, then the hash of
`Packages`, then the hash of the deb). The source of Cloudflare in `/etc/apt/sources.list.d/` is then switched off (`Enabled: no`), and the deb
comes from `stable`. Its `Depends` were tried in the containers of `resolute` and on `stonking` (`apt-get -s install`) before the move.
The key file `/usr/share/keyrings/cloudflare-warp-archive-keyring.gpg` belongs to no package here and stays where it is: the recipe
needs it (`KEYRING` in the environment names another file).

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
- **Not for publication**: these are the vendors' binaries. The repository is read only by this machine (`file:`, or `http://127.0.0.1` through `sgl-apt-serve`) and `pool/` is not
  in git. If the repository is ever put on the network, leave these out.
