#!/bin/zsh
# Build Memo Premium.app with the Command Line Tools only, sign it for this Mac, install to /Applications.
set -euo pipefail
cd "${0:A:h}"

APP_ID=local.bianlitie
OUT=$HOME/Library/Caches/Bianlitie-build
APP="$OUT/Memo Premium.app"
NO_INSTALL=0
[[ "${1:-}" == "--no-install" ]] && NO_INSTALL=1

rm -rf $OUT
mkdir -p $APP/Contents/MacOS $APP/Contents/Resources

# One app for both Apple silicon and Intel Macs.
echo "compiling (arm64 + x86_64)"
swiftc -O -parse-as-library -target arm64-apple-macos15.0 Sources/*.swift -o $OUT/MemoPremium-arm64 &
swiftc -O -parse-as-library -target x86_64-apple-macos15.0 Sources/*.swift -o $OUT/MemoPremium-x86_64 &
wait
lipo -create $OUT/MemoPremium-arm64 $OUT/MemoPremium-x86_64 -output "$APP/Contents/MacOS/MemoPremium"

echo "icon"
swiftc -O Tools/make_icon.swift -o $OUT/make_icon
$OUT/make_icon $OUT/AppIcon.iconset
iconutil -c icns $OUT/AppIcon.iconset -o $APP/Contents/Resources/AppIcon.icns

cat > $APP/Contents/Info.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>$APP_ID</string>
  <key>CFBundleName</key><string>Memo Premium</string>
  <key>CFBundleDisplayName</key><string>Memo Premium</string>
  <key>CFBundleExecutable</key><string>MemoPremium</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST

xattr -cr "$APP"
codesign --force --sign - --options runtime "$APP"
codesign --verify --strict "$APP"

if (( NO_INSTALL )); then
  echo "built: $APP"
  exit 0
fi

echo "installing to /Applications"
DEST=/Applications
pkill -x Bianlitie 2>/dev/null || true
pkill -x MemoPremium 2>/dev/null || true
sleep 1
LSREG=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
for old in ~/Applications/便利贴.app $DEST/便利贴.app; do
  if [ -d "$old" ]; then $LSREG -u "$old" || true; rm -rf "$old"; fi
done
rm -rf "$DEST/Memo Premium.app"
cp -R "$APP" "$DEST/"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DEST/Memo Premium.app"
echo "done"
