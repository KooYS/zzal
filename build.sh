#!/bin/sh
set -e
cd "$(dirname "$0")"
ICON=icons/13-zzal-pencil.png # any 1024px PNG in icons/
mkdir -p Zzal.app/Contents/MacOS Zzal.app/Contents/Resources
SET=$(mktemp -d)/Zzal.iconset
mkdir "$SET"
for size in 16 32 128 256 512; do
  sips -z $size $size "$ICON" --out "$SET/icon_${size}x${size}.png" >/dev/null
  sips -z $((size * 2)) $((size * 2)) "$ICON" --out "$SET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$SET" -o Zzal.app/Contents/Resources/Zzal.icns
cat > Zzal.app/Contents/Info.plist <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.zzal</string>
<key>CFBundleName</key><string>Zzal</string>
<key>CFBundleExecutable</key><string>Zzal</string>
<key>CFBundleIconFile</key><string>Zzal</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
(cd web && npm ci --silent && npm run --silent build)
cp web/dist/index.html web/dist/google.js Zzal.app/Contents/Resources/
swiftc -O -swift-version 5 *.swift -o Zzal.app/Contents/MacOS/Zzal
codesign --force --sign - Zzal.app

# ./build.sh install: put it in Applications and start it
if [ "$1" = install ]; then
  pkill -x Zzal && sleep 1 || true
  rm -rf /Applications/Zzal.app
  mv Zzal.app /Applications/Zzal.app # one copy only, so login start cannot pick the wrong one
  open /Applications/Zzal.app
fi
