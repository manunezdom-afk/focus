#!/usr/bin/env python3
"""Le pone a Focus, en el simulador, menos pila que la de un iPhone de verdad.

El hilo principal de un iPhone tiene 1 MB de pila; el del simulador, 8, como el Mac. La build 96 pasó todas las
pruebas y se cerraba al abrirla en un iPhone: armar la pantalla de Hoy pedía 1,1 MB (25-12-2026). Con esto, una
pantalla que no cabe en un iPhone, o que cabe apenas, tampoco abre en las pruebas. Se arregla con `Apart`
(`ios-native/Focus/Shared/SharedComponents.swift`).

    python3 scripts/pila-de-iphone.py <carpeta con Focus.app adentro>

Se corre después de compilar y antes de probar. Cambia solo la app compilada para el simulador.
"""
import pathlib
import struct
import subprocess
import sys

KB = 768  # Un iPhone da 1008. El cuarto que falta es el margen: cada versión de iOS gasta distinto.
LC_MAIN = 0x80000028


def limit(data: bytearray, base: int) -> int:
    """Cambia el tamaño de pila en una de las partes (arm64 o x86_64) del ejecutable."""
    if struct.unpack_from('<I', data, base)[0] != 0xFEEDFACF:
        return 0
    commands, = struct.unpack_from('<I', data, base + 16)
    at = base + 32
    for _ in range(commands):
        command, size = struct.unpack_from('<II', data, at)
        if command == LC_MAIN:
            struct.pack_into('<Q', data, at + 16, KB * 1024)
            return 1
        at += size
    return 0


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__)
        return 2
    apps = sorted(path for path in pathlib.Path(sys.argv[1]).rglob('Focus.app') if 'iphonesimulator' in str(path))
    if not apps:
        print('No encontré Focus.app para el simulador en', sys.argv[1])
        return 1
    for app in apps:
        binary = app / 'Focus'
        data = bytearray(binary.read_bytes())
        if struct.unpack_from('>I', data, 0)[0] == 0xCAFEBABE:
            parts, = struct.unpack_from('>I', data, 4)
            done = sum(limit(data, struct.unpack_from('>IIIII', data, 8 + 20 * i)[2]) for i in range(parts))
        else:
            done = limit(data, 0)
        if not done:
            print('No pude cambiar la pila de', binary)
            return 1
        binary.write_bytes(data)
        subprocess.run(['codesign', '-f', '-s', '-', '--preserve-metadata=entitlements,identifier', str(app)],
                       check=True, capture_output=True)
        print(f'{app.parent.name}/Focus.app: pila de {KB} KB (un iPhone da 1008)')
    return 0


if __name__ == '__main__':
    sys.exit(main())
