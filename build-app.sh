#!/bin/bash
# Arma MiniClaude.app: compila, le pone ícono e Info.plist, la firma (ad-hoc) y la instala en /Applications.
set -euo pipefail
cd "$(dirname "$0")"

APP=build/MiniClaude.app
DEST=/Applications/MiniClaude.app
[ -w /Applications ] || DEST="$HOME/Applications/MiniClaude.app"

rm -rf build && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "→ Compilando…"
find Sources/MiniClaude -name "*.swift" -print0 | sort -z | xargs -0 swiftc -O -o "$APP/Contents/MacOS/MiniClaude"

echo "→ Ícono…"
swiftc -O make-icon.swift -o build/make-icon
./build/make-icon build/Icon.iconset
iconutil -c icns build/Icon.iconset -o "$APP/Contents/Resources/Icon.icns"

VERSION=$(date +%Y.%m.%d)
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key>            <string>local.miniclaude</string>
  <key>CFBundleName</key>                  <string>MiniClaude</string>
  <key>CFBundleDisplayName</key>           <string>Mini Claude</string>
  <key>CFBundleExecutable</key>            <string>MiniClaude</string>
  <key>CFBundleIconFile</key>              <string>Icon</string>
  <key>CFBundlePackageType</key>           <string>APPL</string>
  <key>CFBundleShortVersionString</key>    <string>$VERSION</string>
  <key>CFBundleVersion</key>               <string>$VERSION</string>
  <key>LSMinimumSystemVersion</key>        <string>14.0</string>
  <key>LSUIElement</key>                   <true/>
  <key>NSHighResolutionCapable</key>       <true/>
  <key>NSDesktopFolderUsageDescription</key>   <string>Para ordenar tu escritorio, colorear carpetas y avisarte cuando haces una captura.</string>
  <key>NSDocumentsFolderUsageDescription</key> <string>Para buscar archivos y mandar los pesados a la tarjeta SD.</string>
  <key>NSDownloadsFolderUsageDescription</key> <string>Para buscar archivos y mandar los pesados a la tarjeta SD.</string>
  <key>NSRemovableVolumesUsageDescription</key> <string>Para guardar tus archivos pesados en la tarjeta SD.</string>
  <key>NSCalendarsFullAccessUsageDescription</key> <string>Para tu resumen del día y organizar tu semana: leo tus eventos y solo agrego los que me pidas, después de mostrártelos. Nunca cambio ni borro los tuyos.</string>
  <key>NSCalendarsUsageDescription</key>   <string>Para tu resumen del día y organizar tu semana: leo tus eventos y solo agrego los que me pidas, después de mostrártelos. Nunca cambio ni borro los tuyos.</string>
  <key>NSRemindersFullAccessUsageDescription</key> <string>Para tu resumen del día: leo tus recordatorios pendientes, nunca los cambio.</string>
  <key>NSRemindersUsageDescription</key>   <string>Para tu resumen del día: leo tus recordatorios pendientes, nunca los cambio.</string>
  <key>NSMicrophoneUsageDescription</key>   <string>Para dictar notas: solo mientras ves que te escucho. El audio no se guarda ni sale de este Mac.</string>
  <key>NSSpeechRecognitionUsageDescription</key> <string>Para transcribir tus notas dictadas en este Mac, sin mandar tu voz a ningún servidor.</string>
  <key>NSAppleEventsUsageDescription</key>    <string>Para buscar en tus Notas, armar tu resumen del día y organizar tu correo en Mail (con tu confirmación), controlar Spotify o Música, y mostrarte archivos en el Finder.</string>
</dict>
</plist>
PLIST

echo "→ Firmando…"
codesign --force --deep -s - "$APP"

echo "→ Instalando en $DEST…"
pkill -x MiniClaude 2>/dev/null || true
sleep 1
rm -rf "$DEST"
mkdir -p "$(dirname "$DEST")"
cp -R "$APP" "$DEST"
open "$DEST"
echo "✓ Listo: $DEST"
