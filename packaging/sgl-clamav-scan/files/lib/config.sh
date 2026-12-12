# Shared settings of the sgl-clamav-scan scripts (sourced, not run).
#
# /etc/sgl-clamav-scan/scan.conf (optional, plain sh) may set:
#   SCAN_USER   the user whose home directory the scans look at (default: the user with uid 1000)
#   SCAN_ROOTS  what the weekly scan walks (default: "/home /tmp")
#   SCAN_JOBS   parallel clamdscan jobs (default: 4)
#   NOTIFY      the program that reports a finished scan (default: clamav-notify-chatwork)
# Patterns that are not scanned: the ones shipped in /usr/share/sgl-clamav-scan/exclude-{dir,file}.re, plus every
# *.re in /etc/sgl-clamav-scan/exclude-dir.d/ and exclude-file.d/ (regular expressions on the whole path, one per line;
# empty lines and lines starting with # are ignored).
SGL_LIB_DIR=${SGL_LIB_DIR:-/usr/lib/sgl-clamav-scan}
SGL_CONF_DIR=${SGL_CONF_DIR:-/etc/sgl-clamav-scan}
SGL_SHARE_DIR=${SGL_SHARE_DIR:-/usr/share/sgl-clamav-scan}

[ -r "$SGL_CONF_DIR/scan.conf" ] && . "$SGL_CONF_DIR/scan.conf"

SCAN_USER=${SCAN_USER:-$(getent passwd 1000 | cut -d: -f1)}
HOME=$(getent passwd "$SCAN_USER" | cut -d: -f6)
if [ -z "$HOME" ]; then
  echo "sgl-clamav-scan: cannot find the home directory of '$SCAN_USER' (set SCAN_USER in $SGL_CONF_DIR/scan.conf)" >&2
  exit 1
fi
export HOME
NOTIFY=${NOTIFY:-/usr/bin/clamav-notify-chatwork}

# merge_patterns <exclude-dir|exclude-file> <output file>: the shipped patterns and the local ones, in one file
merge_patterns() {
  {
    cat "$SGL_SHARE_DIR/$1.re"
    for _f in "$SGL_CONF_DIR/$1.d"/*.re; do
      [ -r "$_f" ] && cat "$_f"
    done
  } | sed '/^[[:space:]]*#/d;/^[[:space:]]*$/d' > "$2"
}
