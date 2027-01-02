#!/bin/bash
# capturas.sh <simulador> <DerivedData> <salida>: toma las capturas de la ficha y arma las láminas. Antes hay que compilar (ver README.md).
# Deja el simulador como va en la ficha (9:41, batería llena, reloj de 24 horas), siembra los datos de ejemplo, corre «Capturas» y lo devuelve como estaba.
U=${1:?falta el simulador}; DD=${2:?falta la carpeta de DerivedData}; SALIDA=${3:?falta la carpeta de salida}
AQUI=$(cd "$(dirname "$0")" && pwd); G="Apple Global Domain"
[ -e "$SALIDA" ] && { echo "$SALIDA ya existe: elige otra carpeta"; exit 1; }
mkdir -p "$SALIDA/capturas" "$SALIDA/laminas" || exit 1

xcrun simctl bootstatus "$U" -b > /dev/null
antes=$(xcrun simctl spawn "$U" defaults read "$G" AppleICUForce24HourTime 2>/dev/null)
xcrun simctl spawn "$U" defaults write "$G" AppleICUForce24HourTime -bool true
xcrun simctl status_bar "$U" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 --operatorName "" > /dev/null 2>&1
xcrun simctl install "$U" "$DD/Build/Products/Debug-iphonesimulator/Focus.app"
xcrun simctl terminate "$U" me.usefocus.app > /dev/null 2>&1
node "$AQUI/seed-demo-data.mjs" "$U"
xcodebuild -xctestrun "$(ls "$DD"/Build/Products/*.xctestrun | head -1)" -destination "id=$U" -resultBundlePath "$SALIDA/prueba.xcresult" \
  -only-testing:FocusUITests/Capturas test-without-building 2>&1 | grep -aE "Test Case.*(passed|failed)|error:" | cut -c1-200
xcrun simctl status_bar "$U" clear
if [ -n "$antes" ]; then
  xcrun simctl spawn "$U" defaults write "$G" AppleICUForce24HourTime -bool "$([ "$antes" = 1 ] && echo true || echo false)"
else
  xcrun simctl spawn "$U" defaults delete "$G" AppleICUForce24HourTime
fi

# Cada foto con su nombre: el resultado de la prueba las guarda con uno al azar.
xcrun xcresulttool export attachments --path "$SALIDA/prueba.xcresult" --output-path "$SALIDA/fotos" > /dev/null
python3 - "$SALIDA" <<'PY'
import json, re, shutil, sys
out = sys.argv[1]
for test in json.load(open(out + "/fotos/manifest.json")):
    for a in test.get("attachments", []):
        name = re.sub(r"_\d+_[0-9A-F-]{36}\.png$", "", a.get("suggestedHumanReadableName", ""))
        if a["exportedFileName"].endswith(".png"): shutil.copy(f"{out}/fotos/{a['exportedFileName']}", f"{out}/capturas/{name}.png")
PY
rm -rf "$SALIDA/fotos" "$SALIDA/prueba.xcresult"

swiftc -O -parse-as-library -o "$SALIDA/ficha" "$AQUI/ficha.swift" || exit 1
F="$AQUI/../../../public/universo/fuentes"
"$SALIDA/ficha" "$AQUI/lista.json" "$SALIDA/capturas" "$SALIDA/laminas" "$F/inter-display-semibold.woff2" "$F/inter-display-medium.woff2"
