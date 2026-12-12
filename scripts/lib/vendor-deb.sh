# Helpers for the recipes that take a vendor's .deb as it is (discord and obsidian): the recipe fetches the newest one
# straight from the vendor, checks that it is the package and the version expected, and checks (or, the first time, records) its
# sha256 in the SHA256SUMS of the recipe, so that the same version cannot change under us. Nothing is rebuilt or repacked: the
# deb that is registered is the vendor's file, byte for byte, with the vendor's version (no ~smallgearlab).
#
#   vendor_download <url> <file>                       fetch with the system curl (not one of LD_LIBRARY_PATH)
#   vendor_verify <deb> <package> <version> <sums> [sha256 the vendor publishes]
#       <package> and <version> must be what the deb says; if a sha256 is given it must be the deb's; then the sha256 is compared
#       with the line of <version> in <sums> or, when there is none, recorded there (trust on first use).
vendor_download() {
    env -u LD_LIBRARY_PATH /usr/bin/curl -fsSL -o "$2" "$1"
}

vendor_verify() {
    local deb=$1 want_pkg=$2 want_ver=$3 sums=$4 published=${5:-}
    local pkg ver sum recorded
    pkg=$(dpkg-deb -f "$deb" Package)
    ver=$(dpkg-deb -f "$deb" Version)
    if [ "$pkg" != "$want_pkg" ] || [ "$ver" != "$want_ver" ]; then
        echo "the deb is $pkg $ver, expected $want_pkg $want_ver" >&2
        return 1
    fi
    sum=$(sha256sum "$deb" | cut -d' ' -f1)
    if [ -n "$published" ]; then
        [ "$sum" = "$published" ] || { echo "sha256 $sum is not the one the vendor publishes ($published)" >&2; return 1; }
        echo "sha256 matches the digest the vendor publishes: $sum"
    fi
    touch "$sums"
    recorded=$(awk -v v="$ver" '$2 == v { print $1 }' "$sums")
    if [ -n "$recorded" ]; then
        [ "$recorded" = "$sum" ] || { echo "sha256 of $ver changed: recorded $recorded, now $sum" >&2; return 1; }
        echo "sha256 is the one recorded for $ver"
    else
        printf '%s  %s\n' "$sum" "$ver" >> "$sums"
        echo "recorded the sha256 of $ver (first use): $sum"
    fi
}
