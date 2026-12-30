#!/bin/sh
# Builds the Burrow module and puts it in import/Burrow, where the launcher looks.
# Needs cmake, a C++ compiler, cargo and the Qt headers; nothing is downloaded.
# The result stands on its own: build/ can be deleted afterwards.
set -e
here=$(cd "$(dirname "$0")" && pwd)
build=${BURROW_BUILD:-$here/build} out=$here/import/Burrow
cmake -S "$here" -B "$build" -DCMAKE_BUILD_TYPE=Release -DCMAKE_SKIP_RPATH=ON >/dev/null
cmake --build "$build"
mkdir -p "$out"
cp "$build/import/Burrow/qmldir" "$build/import/Burrow/"*.qmltypes "$out/"
# a new file each time: a running scene keeps the old one open
strip --strip-debug -o "$out/.new" "$build/import/Burrow/libburrow.so"
mv -f "$out/.new" "$out/libburrow.so"
if readelf -d "$out/libburrow.so" | grep -Eq 'RUNPATH|RPATH'; then echo "libburrow.so still points into a build folder" >&2; exit 1; fi
ls -l "$out"
