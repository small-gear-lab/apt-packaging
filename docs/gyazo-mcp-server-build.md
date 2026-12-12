# gyazo-mcp-server packaging

`gyazo-mcp-server` of https://crates.io/crates/gyazo-mcp-server (Rust, MIT OR Apache-2.0): a local MCP server for Gyazo (stdio and HTTP).
Our own project, built from the release crate (the source of the tag, pinned by sha256) and kept at the latest release (`upstream-watch`).

| Suite | Version | What |
|---|---|---|
| `resolute` (priority 500) | `0.9.0-1~smallgearlab26.04.1` | `gyazo-mcp-server`: `/usr/bin/gyazo-mcp-server` |

No OAuth client id or secret and no token is in the package or in the build: the program keeps them in the user's settings (`gyazo-mcp-server env set ...`).

## Build

```
scripts/build-in-release.sh resolute gyazo-mcp-server       # ~/.cache/gyazo-mcp-server-dl/build/
sgl-reprepro includedeb resolute <the deb>
```

The crate is the published source of the release (its recorded commit is the one of the tag); the sha256 is pinned in `build.sh`. Built with the Rust of Ubuntu and the crates of `Cargo.lock` (`--locked`); TLS is rustls, so no OpenSSL.
