#!/usr/bin/env python3
"""Por qué se cerró Focus sola: resume cada informe de caída (.ips) de una carpeta.

Uso: python3 scripts/ver-caidas.py ~/Library/Logs/DiagnosticReports
     python3 scripts/ver-caidas.py --ajenas <carpeta>   0: todas son del simulador o de la
     herramienta de pruebas · 1: alguna es de Focus · 2: no hay informes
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


def sin_pantalla(informe):
    """Se murió la pieza del Mac que dibuja por el simulador (visto en iOS 17.5, 30-12-2026)."""
    termino = informe.get("termination") or {}
    return termino.get("namespace") == "METAL" and "SimMetalHost" in json.dumps(termino)


def es_ajena(informe):
    """Cayó por algo que en un iPhone no existe: XCTAutomationSupport, que Xcode mete en la app para probarla, o lo que dibuja
    por el simulador."""
    if sin_pantalla(informe):
        return True
    hilos, culpable = informe.get("threads", []), informe.get("faultingThread", 0)
    imagenes = informe.get("usedImages", [])
    for marco in hilos[culpable].get("frames", []) if culpable < len(hilos) else []:
        nombre = imagenes[marco["imageIndex"]].get("name", "") if marco.get("imageIndex", -1) < len(imagenes) else ""
        if not nombre.startswith("libsystem"):  # strcmp y parecidas: importa quién las llamó
            return nombre.startswith("XCT")
    return False


solo_ajenas = "--ajenas" in sys.argv
ajenas = []
for archivo in sorted(pathlib.Path(sys.argv[-1]).expanduser().rglob("*.ips")):
    cabeza, _, cuerpo = archivo.read_text(errors="replace").partition("\n")
    try:
        cabeza, informe = json.loads(cabeza), json.loads(cuerpo)
    except ValueError:
        continue
    if not str(cabeza.get("bundleID") or cabeza.get("app_name", "")).startswith(("me.usefocus", "Focus")):
        continue
    ajenas.append(es_ajena(informe))
    print(f"\nCAÍDA {archivo.name} · {informe.get('captureTime', cabeza.get('timestamp'))}")
    if ajenas[-1]:
        pieza = "lo que dibuja por el simulador (SimMetalHost)" if sin_pantalla(informe) else "la herramienta de pruebas de Apple (XCTAutomationSupport)"
        print(f"  Es {pieza}, no Focus: en un iPhone no existe.")
        if solo_ajenas:
            continue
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

if solo_ajenas:
    sys.exit(2 if not ajenas else 0 if all(ajenas) else 1)
