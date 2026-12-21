# Tráiler de Focus (diciembre de 2026)

64 segundos, 4K a 60 cuadros, con música. Muestra lo nuevo de los builds 44 a 51.
Reemplaza a `marketing/trailer/`, que todavía usaba el nombre antiguo del asistente.

## Qué cuenta

| Segundos | Escena | Texto en pantalla |
|---|---|---|
| 0–10 | Pensamientos sueltos que se aceleran y se apagan | «Tu cabeza no es una agenda.» |
| 10–14 | Nace la marca orbital y la cámara la atraviesa | «Focus» |
| 14–20 | Hoy | «Todo tu día, de un vistazo.» «Lo próximo.» «Lo importante.» |
| 20–28 | Dictado, recibo en la conversación y Agenda | «Dilo como te salga.» «Focus lo agenda.» |
| 28–34 | Propuesta de un espacio libre | «Encuentra el espacio.» «Tú decides.» |
| 34–40 | Rutinas que se repiten | «Aprende tus costumbres.» «Las aprende en tu iPhone.» |
| 40–44 | Aviso con palabras | «Te lo recuerda como un amigo.» |
| 44–48 | Widgets | «Tu día, sin abrir la app.» |
| 48–52 | Hoy, Pendientes, Agenda, Mes, claro y oscuro | «Todo en un solo lugar.» |
| 52–64 | Marca, ícono y cierre | «Menos en la cabeza. Más en la vida.» |

## Qué es real y qué está compuesto

- Las pantallas de Hoy, Pendientes, Agenda, Mes, propuesta, confirmación y widgets son
  capturas del build 51 en el simulador, con datos de ejemplo.
- La hoja de voz, la pantalla bloqueada con el aviso, la tarjeta de rutina en la cuadrícula
  y los días del calendario están dibujados en `src/screens.js` con los textos de la app.
- El tiempo está comprimido: en la app, dictar y guardar tarda más que en el tráiler.

## Cómo generarlo

Hace falta Google Chrome, `ffmpeg`, Node y Python con `numpy`.

```bash
npm install
python3 music.py                                                   # out/musica.wav
node render.mjs                                                    # horizontal 4K
node render.mjs --size=1080x1920 --out=focus-trailer-vertical.mp4  # vertical
node render.mjs --end=pronto --out=focus-trailer-4k-pronto.mp4     # cierre «Muy pronto»
node render.mjs --stills=3,12,30,61 --out=hoja.jpg                 # solo cuadros sueltos
```

Hay dos cierres: «Descárgala en el App Store» (el normal) y «Muy pronto en el App Store»
(`--end=pronto`), para usar mientras la app no esté publicada.

Los videos quedan en `out/`, que no se sube a git por su tamaño. El 4K tarda unos 20 minutos; no
generes los dos formatos a la vez, porque la gráfica se queda sin memoria (si pasa, el script
reabre Chrome y repite el cuadro).

## Archivos

- `src/scenes.js`: guion, tiempos, cámara y luces de cada escena.
- `src/engine.js`: teléfono, tarjetas, letras, marca orbital, polvo, lente y acabado.
- `src/screens.js`: capturas y piezas compuestas.
- `music.py`: banda sonora original a 120 BPM, sintetizada; los cortes caen en el pulso.
- `render.mjs`: dibuja cada cuadro en Chrome y lo une con la música.
- `assets/fonts/`: Inter, con licencia SIL Open Font License (`LICENSE.txt`).
