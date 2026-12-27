#!/bin/sh
# Quita el componente; antes de salir devuelve el ventilador a macOS. Ejecutar con sudo.
[ "$(id -u)" = 0 ] || { echo "Ejecuta este script con sudo."; exit 1; }
NAME=local.brisa.helper
launchctl bootout system/$NAME 2>/dev/null
rm -f /Library/PrivilegedHelperTools/$NAME /Library/PrivilegedHelperTools/$NAME.version /Library/LaunchDaemons/$NAME.plist /var/run/$NAME.forced
echo "Componente desinstalado."
