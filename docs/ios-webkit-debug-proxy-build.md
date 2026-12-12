# ios-webkit-debug-proxy packaging

`ios_webkit_debug_proxy` of https://github.com/google/ios-webkit-debug-proxy (C, BSD): it proxies the requests of `usbmuxd` over a websocket, so that DevTools can
debug MobileSafari on a real iOS device. Ubuntu has no package of it.

| Suite | Version | What |
|---|---|---|
| `resolute` (priority 500) | `1.9.3-1~smallgearlab26.04.1` | `/usr/bin/ios_webkit_debug_proxy` and its library (no development files) |

It was a copy in `/usr/local` linked against a `libimobiledevice` 1.3.0 that was built by hand; the package is built against Ubuntu's libimobiledevice,
libplist and libusbmuxd (`usbmuxd` is a dependency). Build: `scripts/build-in-release.sh resolute ios-webkit-debug-proxy`, then `sgl-reprepro includedeb resolute <the deb>`.
The tag is `v<version>`; the sha256 of the archive is pinned in `build.sh` (change it with the version).
