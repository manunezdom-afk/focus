"""Ver las pantallas que probó .github/workflows/ios-anteriores.yml (iOS 17 y 18).

  python3 scripts/ver-ios-anteriores.py --imprimir capturas    en GitHub: las escribe en el registro,
                                                              con los pasos y toques de lo que falló
  python3 scripts/ver-ios-anteriores.py <job> <carpeta>        en el Mac: las saca del registro con `gh`
"""
import base64, json, os, plistlib, re, subprocess, sys, tempfile

TROZO, MAXIMO = 4000, 90


def pasos(registro):
    """Lo que hizo cada prueba que falló, con la hora de cada paso."""
    if not os.path.exists(registro):
        return
    prueba = []
    for linea in open(registro, encoding='utf-8', errors='replace'):
        if linea.startswith('Test Case ') and ' started' in linea:
            prueba = []
        prueba.append(linea.rstrip()[:240])
        if linea.startswith('Test Case ') and ' failed (' in linea:
            print('\n'.join(f'PASO {paso}' for paso in prueba[-400:]))


def toques(carpeta, prueba):
    """XCUITest guarda el punto exacto de cada toque de una prueba que falló."""
    guardados = [a for a in prueba['attachments'] if 'Synthesized Event' in a.get('suggestedHumanReadableName', '')]
    for uno in sorted(guardados, key=lambda a: a.get('timestamp', 0)):
        objetos = plistlib.load(open(os.path.join(carpeta, uno['exportedFileName']), 'rb'))['$objects']
        valor = lambda x: objetos[x.data] if isinstance(x, plistlib.UID) else x
        puntos, textos = [], []
        for objeto in objetos:
            if not isinstance(objeto, dict) or 'coordinate.x' not in objeto:
                continue
            punto = tuple(round(float(valor(objeto[f'coordinate.{eje}'])), 1) for eje in 'xy')
            if punto not in puntos:
                puntos.append(punto)
            texto = valor(objeto.get('string'))
            if texto and texto != '$null':
                textos.append(repr(texto))
        print('TOQUE', prueba.get('testIdentifier', ''), uno['suggestedHumanReadableName'].split('_')[0], puntos, *textos)


def imprimir(carpeta):
    pasos(os.path.join(carpeta, 'pasos.txt'))
    vistas = 0
    for prueba in json.load(open(os.path.join(carpeta, 'manifest.json'))):
        try:
            toques(carpeta, prueba)
        except Exception as error:
            print('TOQUE sin leer:', error)
        for foto in prueba['attachments']:
            archivo = os.path.join(carpeta, foto['exportedFileName'])
            if archivo.endswith('.txt') or vistas == MAXIMO:
                continue
            chica = os.path.join(tempfile.gettempdir(), 'foto.jpg')
            subprocess.run(['sips', '-Z', '760', '-s', 'format', 'jpeg', '-s', 'formatOptions', '45', archivo, '--out', chica], capture_output=True)
            if not os.path.exists(chica):
                continue
            datos = base64.b64encode(open(chica, 'rb').read()).decode()
            os.remove(chica)
            vistas += 1
            prueba_corta = prueba.get('testIdentifier', '').split('/')[-1].strip('()')
            print(f"FOTO {vistas} = {prueba_corta} | {foto.get('suggestedHumanReadableName', '')}")
            for i in range(0, len(datos), TROZO):
                print(f'FOTO {vistas} + {datos[i:i + TROZO]}')


def sacar(job, carpeta):
    registro = subprocess.run(['gh', 'api', f'repos/{{owner}}/{{repo}}/actions/jobs/{job}/logs'], capture_output=True, text=True, check=True).stdout
    nombres, datos = {}, {}
    for linea in registro.splitlines():
        hallado = re.search(r'FOTO (\d+) ([=+]) (.*)$', linea)
        if not hallado:
            continue
        numero, tipo, resto = int(hallado[1]), hallado[2], hallado[3]
        if tipo == '=':
            nombres[numero] = resto
        else:
            datos[numero] = datos.get(numero, '') + resto.strip()
    os.makedirs(carpeta, exist_ok=True)
    for numero in sorted(datos):
        limpio = re.sub(r'[^\w·-]+', '_', re.sub(r'_\d+_[0-9A-F-]{36}', '', nombres.get(numero, '')))[:110]
        ruta = os.path.join(carpeta, f'{numero:02d}-{limpio}.jpg')
        with open(ruta, 'wb') as salida:
            salida.write(base64.b64decode(datos[numero]))
        print(ruta)


if __name__ == '__main__':
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    imprimir(sys.argv[2]) if sys.argv[1] == '--imprimir' else sacar(sys.argv[1], sys.argv[2])
