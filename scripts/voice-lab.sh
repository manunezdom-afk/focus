#!/usr/bin/env bash
# Pasa una grabación por el mismo código del dictado dentro del iPhone conectado
# y compara lo que quedó escrito con lo que se dijo. Nadie tiene que hablar y el
# audio no sale del teléfono. Necesita un build Debug y el iPhone desbloqueado.
#
#   scripts/voice-lab.sh corto|largo|corrido [--fail-at=8]
#
# Los textos están en scripts/account-lab/dictados; la voz es la del Mac.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/account-lab/iphone.sh
name="${1:?Falta el dictado: corto, largo o corrido}"; shift
text="scripts/account-lab/dictados/$name.txt"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
say -v "${FOCUS_VOICE:-Paulina}" -f "$text" -o "$work/$name.aiff"
afconvert -f WAVE -d LEI16@16000 -c 1 "$work/$name.aiff" "$work/$name.wav"
iphone_copy "$work/$name.wav" "Documents/voz/$name.wav"
iphone_run 90 "--voice-lab=$name.wav" --speed=3 --tail=2 "$@" > "$work/salida.txt"
python3 scripts/account-lab/comparar.py "$text" "$work/salida.txt"
