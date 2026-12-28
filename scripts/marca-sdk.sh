#!/bin/bash
# marca-sdk.sh <Focus.app del simulador> <sdk, como 26.5>
# Deja la app marcada como armada con ese SDK. iOS mira esa marca para decidir qué aspecto y qué conducta le da: el Mac
# de GitHub con iOS 27 solo trae Xcode 27, y la app que recibe la gente se arma con el 26.
# Comprobado al revés en iOS 26.4: marcada con el 18.5 vuelven la barra y los botones de antes.
set -euo pipefail
app=$1; sdk=$2
dato() { xcrun vtool -show-build "$1" | awk -v que="$2" '$1 == que { print $2; exit }'; }
firma() { codesign -f -s - --preserve-metadata=identifier,entitlements,flags "$1"; }
marca() {
  [ -f "$1" ] || return 0
  xcrun vtool -set-build-version iossim "$(dato "$1" minos)" "$sdk" -replace -output "$1.nuevo" "$1"
  mv "$1.nuevo" "$1"; chmod +x "$1"; firma "$1"
}
for paquete in "$app"/PlugIns/*.appex "$app"; do
  nombre=$(basename "$paquete" | sed -E 's/\.(app|appex)$//')
  marca "$paquete/$nombre"; marca "$paquete/$nombre.debug.dylib"; firma "$paquete"
done
codesign -v "$app"
echo "Focus marcada con el SDK $(dato "$app/Focus" sdk)"
