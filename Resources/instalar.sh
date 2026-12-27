#!/bin/sh
# Instala el componente con permisos de Brisa. Ejecutar con sudo.
set -e
[ "$(id -u)" = 0 ] || { echo "Ejecuta este script con sudo."; exit 1; }
SRC="$(cd "$(dirname "$0")" && pwd)"
NAME=local.brisa.helper
BIN=/Library/PrivilegedHelperTools/$NAME
PLIST=/Library/LaunchDaemons/$NAME.plist
codesign --verify --strict "$SRC/$NAME"
if launchctl bootout system/$NAME 2>/dev/null; then sleep 2; fi
install -d -o root -g wheel /Library/PrivilegedHelperTools
install -o root -g wheel -m 755 "$SRC/$NAME" "$BIN"
install -o root -g wheel -m 644 "$SRC/$NAME.plist" "$PLIST"
if [ -f "$SRC/componente.version" ]; then install -o root -g wheel -m 644 "$SRC/componente.version" "$BIN.version"; fi
launchctl bootstrap system "$PLIST"
echo "Instalado. Vuelve a Brisa y activa «Controlar ventilador»."
