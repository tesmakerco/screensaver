#!/bin/sh
# Builds the box that made wallpapers run in, and the checker, into import/Wallbox and
# bin/wallpaper-check. Needs cmake, a C++ compiler and the Qt headers; downloads nothing.
set -e
here=$(cd "$(dirname "$0")" && pwd)
build=${WALLBOX_BUILD:-$here/build} out=$here/import/Wallbox
cmake -S "$here" -B "$build" -DCMAKE_BUILD_TYPE=Release -DCMAKE_SKIP_RPATH=ON >/dev/null
cmake --build "$build" -j"$(nproc)"
mkdir -p "$out" "$here/bin"
cp "$build/import/Wallbox/qmldir" "$build/import/Wallbox/"*.qmltypes "$out/"
# a new file each time: a running wallpaper keeps the old one open
strip --strip-debug -o "$out/.new" "$build/import/Wallbox/libwallbox.so" && mv -f "$out/.new" "$out/libwallbox.so"
strip --strip-debug -o "$here/bin/.new" "$build/wallpaper-check" && mv -f "$here/bin/.new" "$here/bin/wallpaper-check"
if readelf -d "$out/libwallbox.so" | grep -Eq 'RUNPATH|RPATH'; then echo "libwallbox.so still points into a build folder" >&2; exit 1; fi
