#!/bin/bash
# Build inside Debian 12. Supply a verified AppImage type-2 runtime for this CPU.
set -euo pipefail
cd "$(dirname "$0")"
make arcveil
arch=$(uname -m)
app=dist/Arcveil
mkdir -p dist
if [[ -e "$app" ]]; then mv "$app" "$(mktemp -d dist/old.XXXXXX)/"; fi
mkdir -p "$app"/{lib,bin,licenses,plugins/platforms}
cp AppRun Arcveil.desktop ../LICENSE ../NOTICE "$app"
cp ../Art/Mark.png "$app/arcveil.png"
cp ../Art/Mark.png "$app/bin"
cp ../Core/Data/kemar.head "$app/bin/"
cp APPIMAGE_RUNTIME_LICENSE "$app/licenses/AppImage-runtime-LICENSE.txt"
cp ../Core/NOTICE.txt "$app/licenses/Headphone-NOTICE.txt"
cp ../Core/Upstream/LICENSE "$app/licenses/Headphone-LICENSE.txt"
cp ../Core/Upstream/MIT-KEMAR-HRTF.txt "$app/licenses/"
cp ../Themes/monkeytype.json "$app/bin/"
cp ../Themes/NOTICE.txt "$app/licenses/Monkeytype-NOTICE.txt"
cp update.py arcveil "$(command -v pactl)" "$app/bin/"
strip "$app/bin/arcveil"
printf '[Paths]\nPlugins=../plugins\n' >"$app/bin/qt.conf"
plugins=$(qmake -query QT_INSTALL_PLUGINS)
cp "$plugins"/platforms/libq{xcb,wayland-generic,wayland-egl,offscreen}.so "$app/plugins/platforms/"
cp -r "$plugins"/wayland-{shell-integration,decoration-client,graphics-integration-client} "$app/plugins/"
# The desktop supplies its graphics driver, glibc and loader.
{
  find "$app/plugins" "$app/bin" -type f \( -name '*.so' -o -name arcveil -o -name pactl \) -exec ldd {} \; |
    awk '/=> \// { print $3 }' | sort -u |
    while read -r lib; do
      case "$(basename "$lib")" in
        libc.so.*|libpthread.*|libm.so.*|libdl.so.*|librt.so.*|libresolv.so.*|libGLX_mesa*|libstdc++.*|libgcc_s.*) continue;;
      esac
      cp -L "$lib" "$app/lib/"
      echo "*/$(basename "$(readlink -f "$lib")")"
    done
  echo /usr/bin/pactl
  find "$plugins" -name '*.so'
} | xargs dpkg-query -S 2>/dev/null | cut -d: -f1 | sort -u >dist/deps
while read -r pkg; do
  f="/usr/share/doc/$pkg/copyright"
  if [[ -f "$f" ]]; then cp -L "$f" "$app/licenses/$pkg"; fi
  dpkg-query -W -f='${source:Package} ${source:Version}\n' "$pkg" >> "$app/licenses/packages"
done <dist/deps
cp -rL /usr/share/common-licenses "$app/licenses/"
printf '%s\n' 'Debian bookworm shared libraries. Sources by package and version at https://snapshot.debian.org/package/ and https://sources.debian.org/. AppImage runtime https://github.com/AppImage/type2-runtime' >"$app/licenses/SOURCES"
if [[ -n ${RUNTIME:-} ]]; then
    file="dist/Arcveil-$arch.AppImage"
    mksquashfs "$app" dist/image.sqfs -noappend -comp zstd -no-progress -processors 3
    cat "$RUNTIME" dist/image.sqfs >"$file"
    chmod +x "$file"
    sha256sum "$file"
fi

tar -czf "dist/Arcveil-$arch.tar.gz" -C dist Arcveil
