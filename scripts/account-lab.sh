#!/usr/bin/env bash
# Pruebas de verdad en la cuenta abierta en el iPhone conectado: escribe y dicta
# en la conversación real, con la agenda real y el servidor de producción,
# compara con lo esperado y deja la cuenta como estaba. Cada mensaje cuenta en
# el límite diario de esa persona: pedir permiso antes.
#
#   scripts/account-lab.sh                 todos los casos
#   scripts/account-lab.sh C04,C18         solo esos
#   scripts/account-lab.sh --plan          plan y mensajes usados hoy
#   scripts/account-lab.sh --clean         borra lo que dejó una prueba cortada
#
# Los casos y lo que tiene que quedar están en scripts/account-lab/casos.py. Los
# dictados se copian antes con scripts/voice-lab.sh. Necesita un build Debug y el
# iPhone desbloqueado con la pantalla encendida.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/account-lab/iphone.sh
case "${1:-}" in
  --plan) iphone_run 60 --account-lab-plan | grep '^LAB'; exit ;;
  --clean) iphone_run 150 --account-lab-clean | grep '^LAB'; exit ;;
esac
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
python3 scripts/account-lab/casos.py "$work/casos.json"
iphone_copy "$work/casos.json" Documents/pruebas/casos.json
iphone_run 1500 --account-lab=casos.json ${1:+"--only=$1"} > "$work/salida.txt"
# La salida trae datos de la persona: se muestra aquí y no se guarda en el repositorio.
python3 scripts/account-lab/evaluar.py "$work/salida.txt"
