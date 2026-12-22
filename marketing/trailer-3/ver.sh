#!/bin/bash
# Vista rápida: ./ver.sh plano "cuadros" [ancho×alto] [muestras] [columnas] [ancho en la hoja]
cd "$(dirname "$0")"; PY=/Applications/Blender.app/Contents/Resources/5.3/python/bin/python3.13; OUT=${VER:-/tmp/focus-ver}/$1; mkdir -p "$OUT"
R=${3:-640x360}; blender -b -P blender/render.py -- --shot "$1" --frames "$2" --res "$R" --spp "${4:-16}" --out "$OUT" --force 2>&1 | grep -E "^(OK|AVISO)|Error|error:|Traceback|File \"|^[A-Z][a-zA-Z]*Error" | head -${LINEAS:-14}
F=(); for f in ${2//,/ }; do F+=("$OUT/$(printf %05d "$f").exr"); done; $PY post/hoja.py "$OUT.jpg" "${5:-3}" "${6:-600}" "${F[@]}"
