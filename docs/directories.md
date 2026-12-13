# Where the files of a build are

The directories follow the XDG Base Directory Specification: the variable is used when it is set, and the default is the one of the table.
The container of a build has its own home (`~/.cache/sgl-build/<codename>/home`, which is `$HOME` there) and the same layout inside it, except for `orig`, which is the one of the host.

| What | Where | Why there |
|---|---|---|
| The sources that the debs are built from (`orig`: the upstream tarballs, the `vendor` tarballs of the Rust applications) | `$XDG_DATA_HOME/sgl-packaging/<codename>/<package>/orig` (default `~/.local/share/sgl-packaging/<codename>/<package>/orig`), one for each release; the container of a release has the directory of its release mounted at the same path | Not a cache: to make one again takes the network and time, and the upstream may have changed or be gone. Do not delete it to free disk. One for each release because some of them are made from the source of that release (ngtcp2) or their `vendor` depends on the release (the `-sys` crates). |
| Downloads, work trees, build output, the debs a build writes (`<name>-dl/…`) | `$XDG_CACHE_HOME/<name>-dl` (default `~/.cache/<name>-dl`) | Can be made again. |
| The state of the builds for a release (`status.tsv`, the logs, the home of the container) | `$XDG_CACHE_HOME/sgl-build/<codename>` | Can be made again (the Bazel cache, the work tree of mozc, and the sources of the container are in the home; they are made again the next time). |
| The repository itself (`repos/`, with the debs) | `~/.local/share/apt/repos` | The result. |

`scripts/migrate-orig.sh` moves the `orig` directories of the older layouts (`~/.cache/<name>-dl/orig`, `sgl-packaging/<package>/orig`, and the ones in the home of a container) to the place above.
