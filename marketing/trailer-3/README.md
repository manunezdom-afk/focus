# Tráiler de Focus con Blender (diciembre de 2026)

75 segundos a 24 cuadros por segundo, como el cine. Cada plano es una escena 3D trazada con
Cycles: luz real, desenfoque de lente y de movimiento reales. La música es original y se
escribió para estos cortes. Es la versión más épica de `marketing/trailer-2/`.

## La idea

El mar es la cabeza. Una tormenta de notas de papel, el mundo se detiene, todo se apaga y de un
punto de luz nace la marca. Focus ordena el día, llega el aviso de un amigo, respiras, y al
amanecer las notas se vuelven pájaros que cruzan la marca.

| Segundos | Escena | Texto en pantalla |
|---|---|---|
| 0–10 | Una nota cae al mar, tormenta, torbellino | |
| 10–14,5 | El tiempo se detiene; implosión | «Tu cabeza no es una agenda.» |
| 15–21 | Nace la marca orbital sobre agua negra | «Focus» |
| 21–25 | Detalles del teléfono | |
| 25–29,5 | Hoy | «Todo tu día, de un vistazo.» |
| 29,5–33 | Dictado: un campo de barras que responde a la voz | la frase, palabra por palabra |
| 33–35,5 | La frase se vuelve bloques de la Agenda | «Dilo como te salga.» «Focus lo agenda.» |
| 35,5–40 | Un hueco libre entre bloques; propuesta | «Encuentra el espacio.» «Tú decides.» |
| 40–44,5 | El mes como ciudad de noche; una rutina se enciende | «Aprende tus costumbres.» |
| 44,5–49,5 | Una mesa de noche: el aviso de las 14:50 y el mensaje de las 18:30 | «Te lo recuerda como un amigo.» «Y te escribe primero.» |
| 49,5–54 | Una sola nota en calma | «Respira.» |
| 54–62 | Amanecer, notas que se vuelven pájaros, montaje | «Menos en la cabeza.» «Todo en un solo lugar.» |
| 62–66 | La marca gigante sobre el mar | «Más en la vida.» |
| 66–75 | Marca, lema y cierre | «Muy pronto…» o «Descárgala en el App Store», «Gratis · Empieza sin cuenta» |

## Qué es real y qué está compuesto

- Las pantallas de Hoy, Pendientes, Agenda, Mes y la propuesta son capturas de la app en el
  simulador, con datos de ejemplo (vienen de `../trailer-2/assets`).
- La hoja de voz, la pantalla bloqueada con el aviso y el mensaje, y las piezas sueltas (bloques,
  días del mes, tarjetas) están dibujadas en `texturas.mjs` con los textos de la app.
- El tiempo está comprimido: en la app, dictar y guardar tarda más.
- «Te escribe primero» son los mensajes del día: vienen apagados y la persona los activa.

## Cómo generarlo

Hace falta macOS con Blender 5.3 (`brew install --cask blender`), Google Chrome, `ffmpeg`, Node y
Python con `numpy`.

```bash
npm install
npm run tex                 # texturas, textos y cielos        → tex/
npm run musica              # banda sonora y mezcla             → out/musica.wav
./rendir.sh h               # cuadros horizontales              → out/h/…   (varias horas; se puede retomar)
./rendir.sh v               # cuadros verticales                → out/v/…
PY=/Applications/Blender.app/Contents/Resources/5.3/python/bin/python3.13
$PY post/montaje.py h pronto    # 3840×2160 con «Muy pronto en el App Store»
$PY post/montaje.py h tienda    # 3840×2160 con «Descárgala en el App Store»
$PY post/montaje.py v pronto    # 1080×1920
./post/revisar.sh out/focus-trailer-3-4k-pronto.mp4     # formato, negros, sonoridad y hoja de cuadros
./post/livianas.sh out/focus-trailer-3-4k-pronto.mp4    # copia de menos de 30 MB para mandar por mensaje
```

Con prisa: `./entregar.sh h` (o `v`) espera a que termine el render, monta en 1080p con los dos
finales, mide el resultado y deja las copias de menos de 30 MB en `out/focus-trailer-3-movil-*.mp4`.

Para rehacer un plano: borra su carpeta en `out/h/` (o los cuadros malos), corre `./rendir.sh h P16`
y borra los tramos de `out/tramos/h/` que lo contienen antes de volver a montar. En una Mac de 8 GB,
una sola instancia de Blender a la vez.

Vistas rápidas: `./ver.sh P12 722,755` para un plano, `./previas.sh v` para ver los encuadres de
todos los planos con sus textos y `$PY post/montaje.py h --cuadros 12.5,33.1 --hoja prueba.jpg`
para el montaje.

El vertical no es un recorte: es otro render. En `planos.py`, `VZ` y `VY` acercan y bajan la cámara
de cada plano solo en ese formato.

`out/` y `tex/` no se suben a git por su tamaño.

## Archivos

- `blender/planos.py`: todos los planos; `blender/piezas.py`: teléfono, marca, mar, notas, pájaros;
  `blender/lib.py`: materiales y utilidades; `blender/cielo.py`: los dos cielos.
- `texturas.mjs` y `textos.mjs`: lo que se dibuja en 2D.
- `musica/orquesta.py`: los instrumentos (síntesis propia, sin muestras de terceros);
  `musica/musica.py`: la partitura a 120 BPM; `musica/mezcla.py`: mezcla y volumen por escena;
  `musica/medir.py`: sonoridad, picos y sincronía con los cortes.
- `post/acabado.py`: revelado de los cuadros; `post/montaje.py`: transiciones, textos, grano y video.
- Letra: Inter, con licencia SIL Open Font License (`../trailer-2/assets/fonts/LICENSE.txt`).
