#!/bin/zsh
# Derler ve "Dwindle.app" paketini bu klasöre kurar.
# release.sh iki değişken verir: DWINDLE_EVRENSEL=1 Apple Silicon ve Intel için birlikte derler, DWINDLE_IMZA imza kimliğidir.
set -e
cd "${0:A:h}"
DERLE=(-c release)
# Klasör yolu, içindeki kullanıcı adıyla birlikte uygulamaya yazılmasın.
[[ -n "$DWINDLE_EVRENSEL" ]] && DERLE+=(--arch arm64 --arch x86_64 -Xswiftc -file-prefix-map -Xswiftc "$PWD=.")
swift build "${DERLE[@]}"
CIKTI="$(swift build "${DERLE[@]}" --show-bin-path)"
A="Dwindle.app"
mkdir -p "$A/Contents/MacOS" "$A/Contents/Resources"
# Çalışan uygulamanın dosyası üzerine yazılırsa macOS uygulamayı kapatır; yeni dosya konur.
rm -f "$A/Contents/MacOS/Dwindle"
cp "$CIKTI/Dwindle" "$A/Contents/MacOS/Dwindle"
[[ -n "$DWINDLE_EVRENSEL" ]] && strip -S -x "$A/Contents/MacOS/Dwindle"
cp docs/Dwindle.icns "$A/Contents/Resources/Dwindle.icns"
cat > "$A/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleLocalizations</key><array><string>en</string><string>tr</string></array>
<key>CFBundleExecutable</key><string>Dwindle</string>
<key>CFBundleIconFile</key><string>Dwindle</string>
<key>CFBundleIdentifier</key><string>io.github.aziztozlu.dwindle</string>
<key>CFBundleName</key><string>Dwindle</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.1.1</string>
<key>CFBundleVersion</key><string>3</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>LSMultipleInstancesProhibited</key><true/>
</dict></plist>
P
if [[ -n "$DWINDLE_IMZA" ]]; then
  codesign --force --options runtime --timestamp --sign "$DWINDLE_IMZA" "$A"
else
  codesign --force --options runtime --sign - "$A"
fi
