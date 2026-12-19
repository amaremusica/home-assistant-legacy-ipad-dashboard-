#!/bin/bash
# Podpisuje build/HAPanel.app profilem deweloperskim i robi build/HAPanel.ipa.
#
#   ./sign.sh                        # sam znajdzie profil "iOS Team Provisioning Profile: *"
#   ./sign.sh mojprofil.mobileprovision
#
# Profil musi zawierać UDID iPada (developer.apple.com → Devices).
set -euo pipefail
cd "$(dirname "$0")"

APP="build/HAPanel.app"
[ -d "$APP" ] || { echo "Najpierw ./build.sh"; exit 1; }

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
decode() { security cms -D -i "$1" > "$2" 2>/dev/null; }
pb() { /usr/libexec/PlistBuddy -c "Print :$1" "$2" 2>/dev/null; }

PROFILE="${1:-}"
if [ -z "$PROFILE" ]; then
  # Najnowszy wildcardowy profil deweloperski z Xcode.
  best=0
  for f in ~/Library/Developer/Xcode/UserData/Provisioning\ Profiles/*.mobileprovision \
           ~/Library/MobileDevice/Provisioning\ Profiles/*.mobileprovision; do
    [ -f "$f" ] || continue
    decode "$f" "$TMP/c.plist" || continue
    [[ "$(pb Entitlements:application-identifier "$TMP/c.plist")" == *.\* ]] || continue
    [ "$(pb Entitlements:get-task-allow "$TMP/c.plist")" = "true" ] || continue
    t=$(stat -f %m "$f"); if [ "$t" -gt "$best" ]; then best=$t; PROFILE="$f"; fi
  done
  [ -n "$PROFILE" ] || { echo "Nie znalazłem profilu — podaj ścieżkę do .mobileprovision"; exit 1; }
fi
decode "$PROFILE" "$TMP/profile.plist"
echo "==> Profil: $(pb Name "$TMP/profile.plist")  (ważny do $(pb ExpirationDate "$TMP/profile.plist"))"

# Bundle ID: z profilu, chyba że profil jest wildcardem (wtedy zostaje z Info.plist).
APPID="$(pb Entitlements:application-identifier "$TMP/profile.plist")"
PREFIX="${APPID%%.*}"
if [[ "$APPID" != *\* ]]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier ${APPID#*.}" "$APP/Info.plist"
fi
BUNDLE_ID="$(pb CFBundleIdentifier "$APP/Info.plist")"
echo "==> Bundle ID: $BUNDLE_ID"

# Certyfikat: pierwszy z profilu, który mamy w pęku kluczy.
IDENTITY=""
KEYCHAIN_IDS="$(security find-identity -v -p codesigning)"
i=0
while plutil -extract "DeveloperCertificates.$i" raw -o "$TMP/cert.b64" "$TMP/profile.plist" 2>/dev/null; do
  sha=$(base64 -D -i "$TMP/cert.b64" | shasum -a 1 | awk '{print toupper($1)}')
  if grep -q "$sha" <<<"$KEYCHAIN_IDS"; then IDENTITY="$sha"; break; fi
  i=$((i+1))
done
[ -n "$IDENTITY" ] || { echo "Brak w pęku kluczy certyfikatu pasującego do profilu"; exit 1; }
echo "==> Certyfikat: $(grep "$IDENTITY" <<<"$KEYCHAIN_IDS" | sed 's/.*"\(.*\)"/\1/')"

# Uprawnienia: z profilu, z konkretnym bundle ID zamiast '*'.
plutil -extract Entitlements xml1 -o "$TMP/ent.plist" "$TMP/profile.plist"
/usr/libexec/PlistBuddy -c "Set :application-identifier $PREFIX.$BUNDLE_ID" "$TMP/ent.plist"
/usr/libexec/PlistBuddy -c "Delete :keychain-access-groups" "$TMP/ent.plist" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Add :keychain-access-groups array" "$TMP/ent.plist"
/usr/libexec/PlistBuddy -c "Add :keychain-access-groups:0 string $PREFIX.$BUNDLE_ID" "$TMP/ent.plist"

cp "$PROFILE" "$APP/embedded.mobileprovision"
codesign -f -s "$IDENTITY" --entitlements "$TMP/ent.plist" --timestamp=none --generate-entitlement-der "$APP"
codesign -v --strict "$APP"

rm -rf build/Payload build/HAPanel.ipa
mkdir build/Payload && cp -R "$APP" build/Payload/
(cd build && zip -qry HAPanel.ipa Payload && rm -rf Payload)

echo "==> Urządzenia w profilu:"
pb ProvisionedDevices "$TMP/profile.plist" | sed -n 's/^ *\([0-9A-Fa-f-]\{20,\}\)$/   \1/p'
echo "Gotowe: build/HAPanel.ipa"
echo "Instalacja: ideviceinstaller -i build/HAPanel.ipa   (brew install ideviceinstaller)"
