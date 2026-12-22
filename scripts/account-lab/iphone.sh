# Ayudas para hablar con el iPhone conectado. FOCUS_DEVICE_ID elige uno.
iphone_id() {
  if [[ -n "${FOCUS_DEVICE_ID:-}" ]]; then echo "$FOCUS_DEVICE_ID"; return; fi
  local list; list="$(mktemp)"
  xcrun devicectl list devices --json-output "$list" >/dev/null
  python3 - "$list" <<'PY'
import json, sys
devices = json.load(open(sys.argv[1]))["result"]["devices"]
ready = [d["identifier"] for d in devices if d["hardwareProperties"].get("platform") == "iOS"
         and d["connectionProperties"].get("pairingState") == "paired" and d["connectionProperties"].get("tunnelState") != "unavailable"]
print(ready[0]) if ready else sys.exit("Conecta el iPhone y desbloquéalo.")
PY
}
iphone_copy() {
  xcrun devicectl device copy to --device "$(iphone_id)" --domain-type appDataContainer \
    --domain-identifier me.usefocus.app --source "$1" --destination "$2" >/dev/null
}
# iphone_run <segundos máximos> <argumentos…>: abre Focus y muestra lo que imprime.
# Cierra Focus si estaba abierto: primero se le pregunta a quien usa el iPhone.
iphone_run() {
  [[ "${IPHONE_LIBRE:-}" == 1 ]] || { echo "Esto cierra Focus en el iPhone. Pregunta a su dueño y repite con IPHONE_LIBRE=1." >&2; return 1; }
  local limit="$1"; shift
  xcrun devicectl device process launch --console --terminate-existing --device "$(iphone_id)" me.usefocus.app -- "$@" 2>&1 &
  local app=$!; ( sleep "$limit"; kill "$app" 2>/dev/null ) & local timer=$!
  wait "$app" 2>/dev/null || true; kill "$timer" 2>/dev/null || true
}
