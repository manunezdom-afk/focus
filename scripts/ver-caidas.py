#!/usr/bin/env python3
"""Por qué se cerró Focus sola: resume cada informe de caída (.ips) de una carpeta.

Uso: python3 scripts/ver-caidas.py ~/Library/Logs/DiagnosticReports
"""
import json
import pathlib
import sys

LINEAS = 28


def marcos(lista, imagenes):
    for marco in lista[:LINEAS]:
        imagen = imagenes[marco["imageIndex"]].get("name", "?") if marco.get("imageIndex", -1) < len(imagenes) else "?"
        lugar = f" ({marco['sourceFile']}:{marco.get('sourceLine', '?')})" if marco.get("sourceFile") else ""
        yield f"    {imagen}  {marco.get('symbol') or hex(marco.get('imageOffset', 0))}{lugar}"


for archivo in sorted(pathlib.Path(sys.argv[1]).expanduser().rglob("*.ips")):
    cabeza, _, cuerpo = archivo.read_text(errors="replace").partition("\n")
    try:
        cabeza, informe = json.loads(cabeza), json.loads(cuerpo)
    except ValueError:
        continue
    if not str(cabeza.get("bundleID") or cabeza.get("app_name", "")).startswith(("me.usefocus", "Focus")):
        continue
    print(f"\nCAÍDA {archivo.name} · {informe.get('captureTime', cabeza.get('timestamp'))}")
    print("  excepción:", json.dumps(informe.get("exception", {}), ensure_ascii=False))
    print("  término:", json.dumps(informe.get("termination", {}), ensure_ascii=False))
    for origen, textos in (informe.get("asi") or {}).items():
        print(f"  {origen}: {' '.join(map(str, textos))[:1500]}")
    imagenes = informe.get("usedImages", [])
    if informe.get("lastExceptionBacktrace"):
        print("  excepción lanzada en:", *marcos(informe["lastExceptionBacktrace"], imagenes), sep="\n")
    hilos = informe.get("threads", [])
    culpable = informe.get("faultingThread", 0)
    for numero in dict.fromkeys([culpable, 0]):
        if numero < len(hilos):
            hilo = hilos[numero]
            print(f"  hilo {numero}{' (el que cayó)' if numero == culpable else ''} · {hilo.get('queue') or hilo.get('name') or ''}")
            print(*marcos(hilo.get("frames", []), imagenes), sep="\n")
