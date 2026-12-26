#!/bin/zsh
# İndirilecek paketi hazırlar: dist/Dwindle-<sürüm>.dmg. Hiçbir şeyi yayınlamaz.
#   ./release.sh           Developer ID ile imzalar, Apple'a onaylatır.
#   ./release.sh --dene    İmza kimliği ve Apple onayı olmadan dener; çıkan dosya dağıtılmaz.
# Bir kez gerekir: Xcode > Settings > Accounts > Manage Certificates > + > Developer ID Application, sonra
#   xcrun notarytool store-credentials dwindle
# Apple hesabı ve parola yalnız anahtar zincirinde durur; bu depoya yazılmaz.
set -e
set -o pipefail
cd "${0:A:h}"
PROFIL="${DWINDLE_PROFIL:-dwindle}"
[[ -z "$1" || "$1" == "--dene" ]] || { echo "Bilinmeyen seçenek: $1"; exit 1; }

if [[ "$1" != "--dene" ]]; then
  [[ -z "$(git status --porcelain)" ]] || { echo "Kaydedilmemiş değişiklik var; paket depodaki koddan çıkmalı."; exit 1; }
  if [[ -z "$DWINDLE_IMZA" ]]; then
    KIMLIKLER=("${(@f)$(security find-identity -v -p codesigning | awk '/Developer ID Application/ {print $2}')}")
    [[ -n "$KIMLIKLER[1]" ]] || { echo "Anahtar zincirinde Developer ID Application sertifikası yok."; exit 1; }
    (( $#KIMLIKLER == 1 )) || { echo "Birden çok Developer ID var; DWINDLE_IMZA ile birini seç."; exit 1; }
    export DWINDLE_IMZA="$KIMLIKLER[1]"
  fi
  xcrun notarytool history --keychain-profile "$PROFIL" >/dev/null || { echo "Önce: xcrun notarytool store-credentials $PROFIL"; exit 1; }
else
  unset DWINDLE_IMZA
fi

swift test
rm -rf Dwindle.app dist
DWINDLE_EVRENSEL=1 ./build.sh

IKILI=Dwindle.app/Contents/MacOS/Dwindle
for TUR in arm64 x86_64; do
  lipo "$IKILI" -verify_arch "$TUR" || { echo "Pakette $TUR yok."; exit 1; }
done
if strings -a -arch all "$IKILI" | grep -F -e "$HOME" -e "$PWD"; then echo "Uygulamada bu Mac'in klasör yolu kalmış."; exit 1; fi
codesign --verify --strict --verbose=2 Dwindle.app

SURUM="$(plutil -extract CFBundleShortVersionString raw Dwindle.app/Contents/Info.plist)"
DMG="dist/Dwindle-$SURUM.dmg"
ICERIK="$(mktemp -d)"
trap 'rm -rf "$ICERIK"' EXIT
mkdir -p dist

onayla() {  # Apple reddederse sebebini yazar ve durur.
  local sonuc kimlik durum
  sonuc="$(xcrun notarytool submit "$1" --keychain-profile "$PROFIL" --wait --output-format json)" || true
  kimlik="$(plutil -extract id raw -o - - <<< "$sonuc")"
  durum="$(plutil -extract status raw -o - - <<< "$sonuc")"
  if [[ "$durum" != "Accepted" ]]; then
    echo "Apple onaylamadı: $durum"
    xcrun notarytool log "$kimlik" --keychain-profile "$PROFIL"
    exit 1
  fi
}

# Onay hem uygulamaya hem diske iliştirilir; ilk açılış internet olmadan da çalışır.
if [[ -n "$DWINDLE_IMZA" ]]; then
  ditto -c -k --keepParent Dwindle.app "$ICERIK/onay.zip"
  onayla "$ICERIK/onay.zip"
  rm "$ICERIK/onay.zip"
  xcrun stapler staple Dwindle.app
fi
ditto Dwindle.app "$ICERIK/Dwindle.app"
ln -s /Applications "$ICERIK/Applications"
hdiutil create -volname Dwindle -srcfolder "$ICERIK" -fs HFS+ -format UDZO "$DMG"
if [[ -n "$DWINDLE_IMZA" ]]; then
  codesign --timestamp --sign "$DWINDLE_IMZA" "$DMG"
  onayla "$DMG"
  xcrun stapler staple "$DMG"
  spctl --assess --type execute --verbose=2 Dwindle.app
  spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"
fi
shasum -a 256 "$DMG"
