#!/bin/zsh
# Derler ve "Dwindle.app" paketini bu klasöre kurar.
set -e
cd "${0:A:h}"
swift build -c release
A="Dwindle.app"
mkdir -p "$A/Contents/MacOS"
# Çalışan uygulamanın dosyası üzerine yazılırsa macOS uygulamayı kapatır; yeni dosya konur.
rm -f "$A/Contents/MacOS/Dwindle"
cp .build/release/Dwindle "$A/Contents/MacOS/Dwindle"
cat > "$A/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleLocalizations</key><array><string>en</string><string>tr</string></array>
<key>CFBundleExecutable</key><string>Dwindle</string>
<key>CFBundleIdentifier</key><string>io.github.aziztozlu.dwindle</string>
<key>CFBundleName</key><string>Dwindle</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>LSMultipleInstancesProhibited</key><true/>
</dict></plist>
P
codesign --force --options runtime --sign - "$A"
