# mcp-language-server packaging

`mcp-language-server` of https://github.com/isaacphi/mcp-language-server (Go, BSD-3-Clause): an MCP server that gives an AI client the
language server of a project (definitions, references, rename, diagnostics). It replaces a copy built by hand into
`~/.local/opt/mcp-language-server`.

| Suite | Version | What |
|---|---|---|
| `resolute` (priority 500) | `0.1.1-1~smallgearlab26.04.1` | `mcp-language-server`. `apt upgrade` takes it. |

## Build

```
~/.local/share/apt/packaging/mcp-language-server/build.sh [version]       # -> ~/.cache/mcp-language-server-dl/build/
sgl-reprepro includedeb resolute ~/.cache/mcp-language-server-dl/build/mcp-language-server_*.deb
sudo apt-get update && sudo apt-get install mcp-language-server
```

Upstream has tags but no release assets, so it is built from the tag: the GitHub archive of `v<version>`, whose embedded commit
id must be the commit the tag points to. Built with the Go of Ubuntu (`golang-go`, 1.26) and `CGO_ENABLED=0`, so the binary is
statically linked (`file` says "statically linked") and the package has no `Depends` beyond `${misc:Depends}`. The modules come
from the Go module proxy as `go.sum` pins them: the build needs the network.

`go version -m` shows the module version as `(devel)`: the build is from the unpacked archive, not from the module cache.

## For a new release

The binary links against nothing, so it would run on any release; it is in the repository of each release for now, with the
release in the version (`~smallgearlab<release>.<N>`, see `README.md`, "Version rules"). It could go into `stable` as well; that
repository holds only `Architecture: all` packages so far.
