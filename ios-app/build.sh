#!/bin/bash
# Buduje HAPanel.app (armv7 + arm64, iOS 10+) przy pomocy obecnego Xcode
# i starego SDK iOS 14.5 (nowe SDK nie mają już bibliotek armv7).
#
#   BUNDLE_ID=pl.twojadomena.hapanel ./build.sh
set -euo pipefail
cd "$(dirname "$0")"

BUNDLE_ID="${BUNDLE_ID:-pl.amaremusica.hapanel}"
SDK_DIR=".sdk/iPhoneOS14.5.sdk"
OUT="build/HAPanel.app"

if [ ! -d "$SDK_DIR" ]; then
  echo "==> Pobieram iPhoneOS14.5.sdk (theos/sdks, jednorazowo)…"
  rm -rf .sdk/repo
  git clone -q --depth 1 --filter=blob:none --sparse https://github.com/theos/sdks.git .sdk/repo
  git -C .sdk/repo sparse-checkout set iPhoneOS14.5.sdk
  mv .sdk/repo/iPhoneOS14.5.sdk "$SDK_DIR"
  rm -rf .sdk/repo
fi

echo "==> Kompiluję"
rm -rf build && mkdir -p "$OUT"
# armv7 w trybie ARM (nie Thumb): nowy linker zapisuje LC_MAIN bez bitu Thumb,
# a dyld z iOS 10 skacze wtedy do kodu Thumb w trybie ARM -> SIGILL przy starcie.
xcrun -sdk iphoneos clang \
  -arch armv7 -arch arm64 \
  -Xarch_armv7 -marm \
  -isysroot "$SDK_DIR" -miphoneos-version-min=10.0 \
  -fobjc-arc -Os -Wall \
  -framework Foundation -framework CoreGraphics -framework UIKit -framework WebKit -framework ImageIO \
  src/main.m -o "$OUT/HAPanel"
xcrun strip -x "$OUT/HAPanel"

echo "==> Składam paczkę .app"
sed "s/__BUNDLE_ID__/$BUNDLE_ID/" resources/Info.plist > "$OUT/Info.plist"
plutil -convert binary1 "$OUT/Info.plist"
printf 'APPL????' > "$OUT/PkgInfo"
cp -R resources/Settings.bundle "$OUT/"
sips -s format png -z 76 76   resources/icon-source.png --out "$OUT/AppIcon76x76~ipad.png"    >/dev/null
sips -s format png -z 152 152 resources/icon-source.png --out "$OUT/AppIcon76x76@2x~ipad.png" >/dev/null

lipo -info "$OUT/HAPanel"
echo "Gotowe: $OUT  (bundle id: $BUNDLE_ID)"
echo "Dalej: ./sign.sh ścieżka/do/profilu.mobileprovision"
