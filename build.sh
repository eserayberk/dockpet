#!/bin/zsh
# DockPet.app oluşturur.
#   ./build.sh           → sadece derler
#   ./build.sh install   → derler, ~/Applications'a kurar ve oradan başlatır
#                          (bilgisayar açılınca otomatik başlama bu kopya için kaydedilir)
#   ARCHS="arm64 x86_64" ./build.sh   → Apple Silicon + Intel (paylaşım için; package.sh bunu kullanır)
set -e
cd "$(dirname "$0")"

APP=DockPet.app
VERSION=${VERSION:-$(git describe --tags --abbrev=0 2>/dev/null | sed "s/^v//")}   # son v* etiketi; uygulama release'lerle bunu kıyaslar
VERSION=${VERSION:-1.0}
CHANNEL=${CHANNEL:-dev}           # release: package.sh (yayın). dev derlemeler ziyarette yalnız birbirini görür
ARCHS=(${=ARCHS:-arm64})
SOURCES=(Sources/**/*.swift)      # yalnız Sources/: art/ ve .claude/ altındaki .swift dosyaları derlemeye girmez; -wmo dosyalar arası inline için
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp art/DockPet.icns "$APP/Contents/Resources/DockPet.icns"   # ikon: DockPet.app/Contents/MacOS/DockPet --icon art ile üretilir

if (( ${#ARCHS} == 1 )); then
  swiftc -O -wmo -parse-as-library $SOURCES -o "$APP/Contents/MacOS/DockPet" \
    -target ${ARCHS[1]}-apple-macos14.0 -framework AppKit -framework SwiftUI -framework ServiceManagement -framework IOKit -framework CoreAudio
else
  # her mimari ayrı (aynı anda) derlenir, sonra tek dosyada birleşir
  TMP=$(mktemp -d)
  for a in $ARCHS; do
    swiftc -O -wmo -parse-as-library $SOURCES -o "$TMP/DockPet-$a" \
      -target $a-apple-macos14.0 -framework AppKit -framework SwiftUI -framework ServiceManagement -framework IOKit -framework CoreAudio \
      > "$TMP/$a.log" 2>&1 &
  done
  wait
  for a in $ARCHS; do
    [[ -f "$TMP/DockPet-$a" ]] || { grep -E 'error' -A3 "$TMP/$a.log" | head -30; echo "Derleme başarısız: $a"; exit 1; }
  done
  lipo -create "$TMP"/DockPet-* -output "$APP/Contents/MacOS/DockPet"
  rm -rf "$TMP"
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>DockPet</string>
  <key>CFBundleDisplayName</key><string>DockPet</string>
  <key>CFBundleIdentifier</key><string>local.dockpet</string>
  <key>CFBundleExecutable</key><string>DockPet</string>
  <key>CFBundleIconFile</key><string>DockPet</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSLocalNetworkUsageDescription</key><string>Zombin aynı ağdaki arkadaşlarının DockPet'ini ziyaret edebilsin ve onların zombileri sana gelebilsin diye.</string>
  <key>DockPetChannel</key><string>$CHANNEL</string>
  <key>NSBonjourServices</key><array><string>_dockpet._tcp</string><string>_dockpet-dev._tcp</string></array>
</dict>
</plist>
PLIST

codesign --force -s - "$APP" >/dev/null 2>&1 || true
echo "Hazır: $(pwd)/$APP"

if [[ "$1" == "install" ]]; then
  DEST="$HOME/Applications/DockPet.app"
  mkdir -p "$HOME/Applications"
  pkill -x DockPet 2>/dev/null || true
  sleep 0.5
  rm -rf "$DEST"
  cp -R "$APP" "$DEST"
  open "$DEST"
  echo "Kuruldu ve başlatıldı: $DEST"
fi
