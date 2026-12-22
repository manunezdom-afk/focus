#!/bin/bash
# Render final, plano por plano y retomable: ./rendir.sh h|v [P01 P02 …]   → out/h/P01/00000.exr
# Los planos de teléfono van a más resolución; lo demás se amplía en el montaje.
cd "$(dirname "$0")"; M=$1; shift; mkdir -p "out/$M"
L=("$@"); [ ${#L[@]} -eq 0 ] && L=(P07 P08 P09 P10 P11 P12 P13 P13b P14 P15 P03 P05 P04 P01 P02 P16 P17 P18a P18b P18c P18d P18e P18f P18g P19 P20)
for n in 1 2; do [ $n = 2 ] && echo "── repaso $(date +%H:%M:%S)"    # la segunda pasada solo completa los cuadros que hayan fallado
for s in "${L[@]}"; do
  case "$M-$s" in h-P10|h-P11|h-P13b|h-P15) R=1920x1080;; h-*) R=1600x900;; v-P10|v-P11|v-P13b|v-P15) R=900x1600;; *) R=720x1280;; esac
  [ $n = 1 ] && echo "── $s $R $(date +%H:%M:%S)"
  nice -n 5 blender -b -P blender/render.py -- --shot "$s" --res "$R" --spp 16 --out "out/$M/$s" 2>&1 | grep --line-buffered -E "^OK|Error|error:|Traceback|File \""
done; done
echo "── fin $(date +%H:%M:%S)"
