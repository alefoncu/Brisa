#!/bin/sh
# Compila, prueba y monta Brisa.app en ~/Applications.
set -e
cd "$(dirname "$0")"
BUILD="$HOME/Library/Caches/Brisa-build"   # fuera de iCloud
swift test --scratch-path "$BUILD" >/dev/null
swift build -c release --scratch-path "$BUILD"
APP="$HOME/Applications/Brisa.app"
mkdir -p "$APP/Contents/MacOS"
# Borrar antes de copiar: sobrescribir en el sitio mata la app abierta (firma inválida).
rm -f "$APP/Contents/MacOS/Brisa"
cp "$BUILD/release/Brisa" "$APP/Contents/MacOS/Brisa"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.brisa.mac</string>
<key>CFBundleName</key><string>Brisa</string>
<key>CFBundleIconName</key><string>Brisa</string>
<key>CFBundleIconFile</key><string>Brisa</string>
<key>CFBundleExecutable</key><string>Brisa</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1</string>
<key>CFBundleDevelopmentRegion</key><string>es</string>
<key>LSMinimumSystemVersion</key><string>26.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
RES="$APP/Contents/Resources"
mkdir -p "$RES"
cp "$BUILD/release/BrisaHelper" "$RES/local.brisa.helper"
cp Resources/instalar.sh Resources/desinstalar.sh Resources/local.brisa.helper.plist "$RES/"
# Huella del código del componente: si cambia, la app pide reinstalarlo.
cat Sources/BrisaHelper/*.swift Sources/CSMC/*.c Sources/CSMCWrite/*.c Sources/BrisaCore/FanGuard.swift \
  Sources/BrisaCore/Balance.swift Sources/BrisaCore/Sensors.swift Sources/BrisaCore/HelperProtocol.swift \
  | shasum -a 256 | cut -c1-16 > "$RES/componente.version"
# Icono con variantes clara y oscura (Icon Composer). Se regenera con: python3 Resources/icono.py
xcrun actool Resources/Brisa.icon --compile "$RES" --app-icon Brisa --platform macosx \
  --minimum-deployment-target 26.0 --output-partial-info-plist "$BUILD/icon.plist" --errors --warnings >/dev/null
# App y componente se reconocen entre sí por la firma del mismo equipo.
ID=$(security find-identity -v -p codesigning | awk '/Apple Development/{print $2; exit}')
[ -n "$ID" ] || { echo "Falta un certificado Apple Development"; exit 1; }
codesign --force --options runtime --identifier local.brisa.helper --sign "$ID" "$RES/local.brisa.helper"
codesign --force --options runtime --sign "$ID" "$APP"
codesign --verify --strict "$APP"
echo "Lista: $APP"
