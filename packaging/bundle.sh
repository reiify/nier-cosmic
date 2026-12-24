#!/bin/bash
# bundle.sh <qt> <quickshell install> <quickshell source> <work dir> : collects the program, the parts of Qt it loads and
# their licences into one folder that runs from anywhere, and packs it. Runs inside the build container.
set -euo pipefail
QTDIR=$1 QS=$2 SRC=$3 W=$4; . /tmp/versions; B=$W/quickshell; mkdir -p "$B"/{bin,lib,plugins,qml,licenses} "$W/out"

cp "$QS/bin/quickshell" "$B/bin/"
[ ! -d "$QS/qml" ] || cp -r "$QS/qml/." "$B/qml/"
for p in platforms/libqwayland wayland-shell-integration/ wayland-graphics-integration-client/libqt-plugin-wayland-egl \
         imageformats/libqsvg imageformats/libqjpeg imageformats/libqico iconengines/libqsvgicon; do
  for f in "$QTDIR/plugins/$p"*.so; do [ -e "$f" ] || continue; mkdir -p "$B/plugins/$(dirname "$p.")"; cp "$f" "$B/plugins/$(dirname "${f#"$QTDIR/plugins/"}")/"; done
done
for m in QtQml QtQuick/Effects QtQuick/Window QtQuick/Layouts QtQuick/Templates QtQuick/Controls/Basic QtQuick/Controls/impl; do
  [ -d "$QTDIR/qml/$m" ] && { mkdir -p "$B/qml/$(dirname "$m")"; cp -r "$QTDIR/qml/$m" "$B/qml/$m"; }
done
for m in QtQuick QtQuick/Controls; do find "$QTDIR/qml/$m" -maxdepth 1 -type f -exec cp {} "$B/qml/$m/" \;; done
find "$B/qml" \( -name '*.qmltypes' -o -name '*.debug' -o -name 'designer' \) -prune -exec rm -rf {} +

# every Qt library something in here asks for, again and again until nothing new turns up; the rest is the system's
patchelf --set-rpath '$ORIGIN/../lib' "$B/bin/quickshell"
needed() { find "$B" -type f \( -name '*.so*' -o -path '*/bin/quickshell' \) -exec patchelf --print-needed {} + | sort -u; }
while :; do
  n=$(ls "$B/lib" | wc -l)
  while read -r lib; do
    [ -e "$B/lib/$lib" ] && continue
    if [ -e "$QTDIR/lib/$lib" ]; then cp -L "$QTDIR/lib/$lib" "$B/lib/$lib"
    elif [[ $lib == libjemalloc* ]]; then cp -L "$(ldconfig -p | awk -v l="$lib" '$1==l{print $NF; exit}')" "$B/lib/$lib"; fi
  done < <(needed)
  [ "$(ls "$B/lib" | wc -l)" = "$n" ] && break
done
find "$B" -type f \( -name '*.so*' -o -path '*/bin/quickshell' \) -exec strip --strip-unneeded {} +
printf '[Paths]\nPrefix = ..\nPlugins = plugins\nQmlImports = qml\n' > "$B/bin/qt.conf"

cp "$SRC/LICENSE" "$B/licenses/quickshell-LGPL-3.0.txt"; cp "$SRC/LICENSE-GPL" "$B/licenses/GPL-3.0.txt"
cat > "$B/licenses/README" <<TXT
This folder holds programs of other people, unchanged except for the build options in packaging/Dockerfile of nier-cosmic.

Quickshell $QUICKSHELL, LGPL-3.0   source: https://github.com/quickshell-mirror/quickshell/archive/refs/tags/v$QUICKSHELL.tar.gz
Qt $QT, LGPL-3.0          source: https://download.qt.io/official_releases/qt/${QT%.*}/$QT/single/
ICU, Unicode License        source: https://github.com/unicode-org/icu
jemalloc, BSD-2-Clause      source: https://github.com/jemalloc/jemalloc

Qt is linked dynamically: the libraries in lib/ can be replaced by your own build of the same version.
TXT
echo "quickshell $QUICKSHELL, qt $QT, release $RELEASE" > "$B/VERSION"

# libraries that must come from the system
for l in $(needed); do [ -e "$B/lib/$l" ] || echo "$l"; done > "$W/out/needs-from-system.txt"
A="quickshell-$QUICKSHELL-qt$QT-$RELEASE-x86_64.tar.xz"
tar -C "$W" --sort=name --owner=0 --group=0 --numeric-owner --mtime='2026-01-01 UTC' -cf - quickshell | xz -9e -T0 > "$W/out/$A"
(cd "$W/out" && sha256sum "$A" > SHA256SUMS)
du -sh "$B" "$W/out/$A"
