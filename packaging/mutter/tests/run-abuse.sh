#!/bin/bash
# Run the protocol-abuse cases against a built, patched mutter, in a headless session of its own (nothing
# of the running desktop is touched), and check that mutter is still there after every one.
#
#   run-abuse.sh [-b <meson build dir>] [-s <patched source dir>] [case...]
#
# Defaults: the dev tree that packaging/mutter/build.sh's notes (docs/mutter-input-method.md) describe,
# ~/.cache/mutter-dl/src/build and ~/.cache/mutter-dl/src/mutter-<upstream>; every case.
#
# Cases (imabuse.c: input method and virtual keyboard only; imti.c: with a window and a text input):
#   probe  vk-short-keymap  vk-huge-keymap  vk-no-keymap  vk-stuck-key  second-im  popup-twice  popup-reuse
#   popup-surface-first  popup-subsurface  bad-text  grab-twice  delete-no-surrounding  delete-with-surrounding  purpose-date
# The first three of the lines above are the ones that took an unfixed build down (SIGBUS, SIGSEGV, SIGSEGV).
set -euo pipefail
for a in "$@"; do
    case "$a" in -h|--help) sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;; esac
done

here=$(cd "$(dirname "$0")" && pwd)
root=$HOME/.cache/mutter-dl
build=$root/src/build
source_dir=$(ls -d "$root"/src/mutter-*/ 2>/dev/null | sed -n '1p')
source_dir=${source_dir%/}
while getopts b:s: opt; do
    case $opt in b) build=$OPTARG ;; s) source_dir=$OPTARG ;; *) exit 2 ;; esac
done
shift $((OPTIND - 1))
cases=("$@")
[ ${#cases[@]} -gt 0 ] || cases=(probe vk-short-keymap vk-huge-keymap vk-no-keymap vk-stuck-key second-im popup-twice popup-reuse \
    popup-surface-first popup-subsurface bad-text grab-twice delete-no-surrounding delete-with-surrounding purpose-date probe)
[ -x "$build/src/mutter" ] || { echo "no mutter in $build (use -b)" >&2; exit 2; }
[ -d "$source_dir/src/wayland/protocol" ] || { echo "no patched source in '$source_dir' (use -s)" >&2; exit 2; }

work=$root/tests
rm -rf "$work"
mkdir -p "$work/bin" "$work/schemas" "$work/cfg/glib-2.0/settings"

# 1. the clients: protocol code from the XML, then the two programs
proto=$source_dir/src/wayland/protocol
sys=/usr/share/wayland-protocols
gen() { # <xml> <name>
    wayland-scanner client-header "$1" "$work/$2-client-protocol.h"
    wayland-scanner private-code "$1" "$work/$2-protocol.c"
}
gen "$proto/input-method-unstable-v2.xml" input-method-unstable-v2
gen "$proto/virtual-keyboard-unstable-v1.xml" virtual-keyboard-unstable-v1
gen "$sys/stable/xdg-shell/xdg-shell.xml" xdg-shell
gen "$sys/unstable/text-input/text-input-unstable-v3.xml" text-input-unstable-v3
cd "$work"
cflags=$(pkg-config --cflags --libs wayland-client)
gcc -O0 -g -Wall -I. -o bin/imabuse "$here/imabuse.c" input-method-unstable-v2-protocol.c \
    virtual-keyboard-unstable-v1-protocol.c $cflags
gcc -O0 -g -Wall -I. -o bin/imti "$here/imti.c" input-method-unstable-v2-protocol.c xdg-shell-protocol.c \
    text-input-unstable-v3-protocol.c $cflags

# 2. the session: the patched schema, the feature on, the two programs trusted
cp "$build"/data/org.gnome.mutter.gschema.xml "$build"/data/org.gnome.mutter.wayland.gschema.xml "$work/schemas/"
glib-compile-schemas "$work/schemas"
printf "[org/gnome/mutter]\nexperimental-features=['input-method-v2']\n" > "$work/cfg/glib-2.0/settings/keyfile"
bus=$(dbus-daemon --session --fork --print-address=1 --print-pid=2 2> "$work/dbus.pid")
cleanup() { kill "$(cat "$work/mutter.pid" 2>/dev/null)" "$(cat "$work/dbus.pid" 2>/dev/null)" 2>/dev/null || true; }
trap cleanup EXIT
export DBUS_SESSION_BUS_ADDRESS=$bus
export MUTTER_INPUT_METHOD_TRUSTED_EXES="$work/bin/imabuse:$work/bin/imti"
GSETTINGS_BACKEND=keyfile XDG_CONFIG_HOME="$work/cfg" GSETTINGS_SCHEMA_DIR="$work/schemas" \
    "$build/src/mutter" --headless --wayland --no-x11 --virtual-monitor 1280x720 \
    --wayland-display=wl-abusetest --mutter-plugin="$build/src/compositor/plugins/libdefault.so" \
    > "$work/mutter.log" 2>&1 &
echo $! > "$work/mutter.pid"
export WAYLAND_DISPLAY=wl-abusetest
for _ in $(seq 40); do [ -S "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY" ] && break; sleep 0.25; done

# 3. the cases
status=0
for c in "${cases[@]}"; do
    case "$c" in delete-*|purpose-*) bin=imti ;; *) bin=imabuse ;; esac
    timeout 30 "$work/bin/$bin" "$c" 2>&1 | sed 's/^/    /' || true
    if kill -0 "$(cat "$work/mutter.pid")" 2>/dev/null; then
        if rg -q 'CRITICAL|assertion|Gtk-CRITICAL' "$work/mutter.log"; then
            echo "[FAIL]  $c: mutter is there, but logged a critical or a failed assertion (log: $work/mutter.log)"
            rg 'CRITICAL|assertion' "$work/mutter.log" | sed 's/^/        /' | cut -c1-200
            status=1
            break
        fi
        echo "[ok]    $c: mutter is still there, nothing critical in its log"
    else
        echo "[CRASH] $c: mutter is gone (log: $work/mutter.log)"
        status=1
        break
    fi
done
exit $status
