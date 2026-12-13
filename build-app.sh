#!/bin/bash
# Arma Clad.app: compila, le pone ícono e Info.plist, la firma y la instala en /Applications.
# Firma: si pones el nombre de un certificado de firma de código de tu llavero en el archivo .firma
# (una línea; no se sube al repo) o en CLAD_SIGN_ID, firma con él y macOS recuerda los permisos entre
# compilaciones. Si no, firma ad-hoc como siempre (y macOS puede volver a pedir Accesibilidad y
# Automatización después de cada compilación). Ninguna de las dos es una firma de Apple: no está notarizada.
set -euo pipefail
cd "$(dirname "$0")"

APP=build/Clad.app
DEST=/Applications/Clad.app
[ -w /Applications ] || DEST="$HOME/Applications/Clad.app"

rm -rf build && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "→ Compilando…"
find Sources -name "*.swift" -print0 | sort -z | xargs -0 swiftc -O -o "$APP/Contents/MacOS/Clad"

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
  <key>CFBundleIdentifier</key>            <string>local.clad</string>
  <key>CFBundleName</key>                  <string>Clad</string>
  <key>CFBundleDisplayName</key>           <string>Clad</string>
  <key>CFBundleExecutable</key>            <string>Clad</string>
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

SIGN_ID="${CLAD_SIGN_ID:-}"
[ -z "$SIGN_ID" ] && [ -f .firma ] && SIGN_ID=$(head -n 1 .firma | tr -d '\r')
if [ -n "$SIGN_ID" ] && ! security find-identity -p codesigning 2>/dev/null | grep -qF "\"$SIGN_ID\""; then
    echo "⚠︎ No encontré el certificado \"$SIGN_ID\" en el llavero: firmo ad-hoc."
    SIGN_ID=""
fi
if [ -n "$SIGN_ID" ]; then
    echo "→ Firmando con \"$SIGN_ID\"…"
    codesign --force --deep --identifier local.clad -s "$SIGN_ID" "$APP"
else
    echo "→ Firmando (ad-hoc)…"
    codesign --force --deep --identifier local.clad -s - "$APP"
fi

echo "→ Instalando en $DEST…"
pkill -x Clad 2>/dev/null || true
pkill -x MiniClaude 2>/dev/null || true      # el nombre anterior
sleep 1
rm -rf "$DEST"
# La app se llamaba MiniClaude: se quita la copia vieja (tus ajustes y archivos los trae Clad al abrir)
for OLD in /Applications/MiniClaude.app "$HOME/Applications/MiniClaude.app"; do
    if [ -d "$OLD" ]; then echo "→ Quitando $OLD (nombre anterior)"; rm -rf "$OLD"; fi
done
mkdir -p "$(dirname "$DEST")"
cp -R "$APP" "$DEST"
open "$DEST"
echo "✓ Listo: $DEST"
