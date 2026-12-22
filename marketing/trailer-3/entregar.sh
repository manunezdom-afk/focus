#!/bin/bash
# De los cuadros al video que se manda: ./entregar.sh h|v
# Espera a que termine el render (out/<formato>/registro.txt), monta en 1080p con los dos finales,
# mide el resultado y deja las copias de menos de 30 MB en out/focus-trailer-3-movil-*.mp4.
cd "$(dirname "$0")"; F=$1; PY=/Applications/Blender.app/Contents/Resources/5.3/python/bin/python3.13
[ "$F" = h ] && { B=out/focus-trailer-3-1080; X=(--mitad 1); } || { B=out/focus-trailer-3-vertical; X=(); }
until [ -f "out/$F/registro.txt" ]; do sleep 5; done; echo "render listo $(date +%H:%M:%S)"
grep -E "Error|error:|Traceback" "out/$F/registro.txt" && echo "AVISO: el render tuvo errores"
$PY post/montaje.py "$F" pronto "${X[@]}" --procesos 4 && $PY post/montaje.py "$F" tienda "${X[@]}" --procesos 3 || exit 1
echo "montaje listo $(date +%H:%M:%S)"
./post/livianas.sh "$B-pronto.mp4" & ./post/revisar.sh "$B-pronto.mp4" "out/hoja-$F.jpg"; wait
echo "copia liviana lista $(date +%H:%M:%S)"
