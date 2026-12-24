#!/bin/bash
# Standin'i iki işlemci için derler, imzalar, zipler (macOS).
set -euo pipefail
cd "$(dirname "$0")"
APP=build/Standin.app
rm -rf build; mkdir -p $APP/Contents/{MacOS,Resources}
for a in arm64 x86_64; do
  swift build -c release --triple $a-apple-macosx13.0 --product Standin
  cp "$(swift build -c release --triple $a-apple-macosx13.0 --show-bin-path)/Standin" build/Standin-$a
done
lipo -create build/Standin-arm64 build/Standin-x86_64 -output $APP/Contents/MacOS/Standin
[ -n "${SEMBOL:-}" ] || strip -x $APP/Contents/MacOS/Standin
cp Info.plist $APP/Contents/; printf 'APPL????' > $APP/Contents/PkgInfo
IS=build/AppIcon.iconset; mkdir -p $IS
for s in 16 32 128 256 512; do
  sips -z $s $s AppIcon-1024.png --out $IS/icon_${s}x$s.png >/dev/null; d=$((s*2)); sips -z $d $d AppIcon-1024.png --out $IS/icon_${s}x$s@2x.png >/dev/null
done
iconutil -c icns $IS -o $APP/Contents/Resources/AppIcon.icns
codesign --force --sign - --timestamp=none $APP; codesign --verify --strict $APP
ditto -c -k --keepParent $APP build/Standin.zip
