# Presentación 3D de Focus (usefocus.me)

La portada de `usefocus.me`: un recorrido por el universo del tráiler 3 que avanza con el scroll. La app web está en `/app`.

## Cómo está hecha

| Pieza | Qué hace |
|---|---|
| `index.html` | Todo el texto y los controles, en orden de lectura. Arriba, el reenvío a `/app` de lo que apuntaba a la raíz. |
| `src/universo/main.js` | Un solo bucle: scroll suavizado, puntero, textos por tramos, enlaces que viajan y versión fija. |
| `src/universo/guion.js` | Traduce el scroll a «capítulo y avance» (`p`, `e` al entrar, `s` al salir). |
| `src/universo/trailer.js` | El único `<video>`: se asoma sin sonido por la marca y ocupa la pantalla en su capítulo. |
| `src/universo/mundo/motor.js` | Imagen: resplandor, destello horizontal, barridos, grano y transparencia. |
| `src/universo/mundo/piezas.js` | Piezas compartidas: marca, agua, notas, teléfono, tarjetas, polvo, chispas. |
| `src/universo/mundo/escenas/` | Una escena por capítulo. |
| `public/universo/` | Tráiler, texturas y letra. |

**El video se ve a través del 3D.** El `<video>` está detrás de un lienzo transparente. Donde una escena escribe alfa 0 (el hueco de la marca, la pantalla del teléfono) aparece el tráiler, sin pasar por la GPU. Por eso los materiales aditivos no deben sumar alfa.

**Contrato de una escena:** `constructor({ env, movil, renderer })`, `cargar()`, `tick({ p, e, s, t, dt, px, py, pv, asp, vertical, movil })` y, si hace falta, `senal(valor)`. Expone `escena`, `camara`, `mira` (revelado) y `video` (dónde poner el tráiler).

**Versión fija:** con «reducir movimiento», sin WebGL 2, sin aceleración gráfica o si la GPU falla, la página se lee entera con el tráiler en su sitio. Para verla: `/?modo=plano`. Para forzar el 3D: `/?modo=3d`.

## Rehacer los archivos

- **Texturas y letra:** `python3 marketing/universo-web/preparar.py marketing` (necesita numpy, pillow, OpenEXR, fonttools y brotli, y las carpetas `trailer-2/assets` y `trailer-3/tex`).
- **Tráiler:** se codifica desde `marketing/trailer-3/out/focus-trailer-3-1080-pronto.mp4` (máster, no está en git):

```bash
sh marketing/universo-web/codificar.sh MASTER.mp4 CARPETA_DE_SALIDA
```

  Salen tres copias: AV1 1080p, HEVC 1080p (`hvc1`, para Safari sin AV1) y H.264 720p para el resto.
- **Destellos:** el montaje original pasaba de 3 destellos por segundo (hasta 6 a los 6 s), un riesgo para personas con epilepsia fotosensible, y aquí arranca solo. `suavizar.vf` oscurece 73 cuadros sueltos y lo deja dentro del límite. Va por número de cuadro: si cambia el montaje, hay que medir otra vez. La copia de redes (`trailer-3/`) no lo lleva.
- **Cuando la app salga en el App Store:** cambiar «Muy pronto en el App Store» en `index.html` por el enlace y usar la versión del tráiler sin «pronto».

## Reglas

- El tráiler y las texturas se guardan 30 días en el navegador: si cambian, cambiar el nombre del archivo.
- No anunciar lo que la app no hace. Los textos se revisaron contra la app del 2026-12-22.
