# Directories that are not scanned (regular expressions on the whole path, as for clamscan --exclude-dir).
# Package-manager caches and build output: the monthly dependency scan (clamav-monthly-deps-scan) looks at those instead.
# Local additions go to /etc/sgl-clamav-scan/exclude-dir.d/*.re
^/home/[^/]+/\.git
^/home/[^/]+/work/.*/\.git/objects$
^/home/[^/]+/\.cache
^/home/[^/]+/\.local/share/JetBrains
^/home/[^/]+/\.config/Code/CachedData
Cache/Cache_Data$
cefcache$
^/home/[^/]+/\.wine/drive_c/windows/system32
^/home/[^/]+/\.wine/drive_c/windows/syswow64
^/home/[^/]+/\.wine/drive_c/windows/mono
^/home/[^/]+/\.gradle
^/home/[^/]+/\.cargo
^/home/[^/]+/\.npm
^/home/[^/]+/\.m2
^/home/[^/]+/\.composer
^/home/[^/]+/\.nuget
^/home/[^/]+/go/pkg/mod
^/home/[^/]+/\.local/share/pnpm
^/home/[^/]+/\.rustup
^/home/[^/]+/\.sdkman
^/home/[^/]+/\.pyenv
^/home/[^/]+/\.rbenv
^/home/[^/]+/\.ghcup
^/home/[^/]+/\.local/opt/zig
^/home/[^/]+/\.jbr
^/home/[^/]+/\.config/Code/CachedExtensionVSIXs
^/home/[^/]+/\.vscode/extensions
^/home/[^/]+/\.npm-global
^/home/[^/]+/VirtualBox VMs
node_modules$
^/home/[^/]+/\.config/google-chrome/OptGuideOnDeviceModel
