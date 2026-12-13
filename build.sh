#!/bin/bash
# Memo.app (Apple Silicon 전용) 빌드. macOS + Xcode 명령어 도구가 필요합니다.
set -euo pipefail
cd "$(dirname "$0")"

APP="build/Memo.app"
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/ko.lproj"

swiftc -swift-version 5 -O -target arm64-apple-macos12.0 -module-name Memo \
  Sources/*.swift -o "$APP/Contents/MacOS/Memo"

cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/ko.lproj/InfoPlist.strings "$APP/Contents/Resources/ko.lproj/InfoPlist.strings"
printf 'APPL????' > "$APP/Contents/PkgInfo"

ICONSET="build/Memo.iconset"
mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" Resources/icon_1024.png --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
  double=$((size * 2))
  sips -z "$double" "$double" Resources/icon_1024.png --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/Memo.icns"
rm -rf "$ICONSET"

codesign --force --sign - "$APP"
codesign --verify --strict --verbose=2 "$APP"
echo "아키텍처: $(lipo -archs "$APP/Contents/MacOS/Memo")"

(cd build && ditto -c -k --keepParent Memo.app Memo.zip)
echo "완료: build/Memo.app, build/Memo.zip"
