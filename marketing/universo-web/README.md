# Presentación 3D de Focus (usefocus.me)

La portada de `usefocus.me`: un recorrido por el universo del tráiler 3 que avanza con el scroll. La app web está en `/app`.

## Cómo está hecha

| Pieza | Qué hace |
|---|---|
| `index.html` | Todo el texto y los controles, en orden de lectura. Arriba, el reenvío a `/app` de lo que apuntaba a la raíz. |
| `src/universo/main.js` | Un solo bucle: scroll suavizado, puntero, textos por tramos, enlaces que viajan y versión fija. |
| `src/universo/guion.js` | Traduce el scroll a «capítulo y avance» (`p`, `e` al entrar, `s` al salir). |
| `src/universo/trailer.js` | El único `<video>`: se asoma sin sonido por la marca y ocupa la pantalla en su capítulo. |
| `src/universo/mundo/motor.js` | Imagen: resplandor, destello horizontal, barridos, suavizado de bordes y transparencia. Elige cuántos píxeles dibujar según el equipo. |
| `src/universo/mundo/index.js` | Prepara y ensaya las escenas, elige cuál se dibuja y cómo se cruza a la siguiente. |
| `src/universo/mundo/piezas.js` | Piezas compartidas: marca, agua, notas, teléfono, tarjetas, polvo, chispas. |
| `src/universo/mundo/escenas/` | Una escena por capítulo. |
| `public/universo/` | Tráiler, texturas y letra. |

**El video se ve a través del 3D.** El `<video>` está detrás de un lienzo transparente. Donde una escena escribe alfa 0 (el hueco de la marca, la pantalla del teléfono) aparece el tráiler, sin pasar por la GPU. Por eso los materiales aditivos no deben sumar alfa.

**Contrato de una escena:** `constructor({ env, movil, renderer })`, `cargar()`, `tick({ p, e, s, t, dt, px, py, pv, asp, vertical, movil })` y, si hace falta, `senal(valor)`. Expone `escena`, `camara`, `mira` (revelado) y `video` (dónde poner el tráiler).

**Versión fija:** con «reducir movimiento», sin WebGL 2, sin aceleración gráfica o si la GPU falla, la página se lee entera con el tráiler en su sitio. Para verla: `/?modo=plano`. Para forzar el 3D: `/?modo=3d`.

## Fluidez y limpieza de la imagen

- **Todo se prepara con el telón cerrado.** La primera vez que la GPU dibuja un material se detiene hasta 100 ms. `ensayar()` dibuja cada escena en miniatura, material por material y con sus reflejos, antes de que se vea el mundo; el titular ya se lee mientras tanto. Hay un tope de 2,6 s: lo que falte sigue después, con la página quieta. Un material o un reflejo nuevo tiene que aparecer en ese ensayo o se notará al llegar.
- **El reloj del ensayo es −50** y las escenas marcan «nunca» con −99: un «nunca» posterior a −50 dejaría el ensayo mal puesto.
- **Resolución:** `calibrar()` mide un cuadro y reparte los píxeles; `cuidar()` baja un escalón si el ritmo no se sostiene. En pantallas densas van 2 muestras por píxel: rinden más los píxeles que las muestras.
- **Sin grano.** Nada de ruido ni sorteos por píxel (tampoco en desenfoques): los desenfoques leen niveles más chicos de la imagen (`conNiveles`) y los relieves van horneados en texturas con niveles. Lo que mide menos de un píxel se apaga en vez de titilar.
- **`techo()`** limita el brillo de cada material a 2,4: por encima, los bordes se ven serrados aunque haya suavizado.
- **Nada de `backdrop-filter` ni `filter: blur`** sobre el lienzo: obligan a recalcular el fondo en cada cuadro.
- **Video:** HEVC 1080p solo si el navegador dice que lo descomprime con un chip (`powerEfficient`); si no, o si no avanza, H.264 720p. AV1 pesaba menos, pero en muchos equipos (por ejemplo, Mac con M1 o M2) lo hace el procesador.
- **Equipos sin gráfica capaz:** si un cuadro cuesta más de 40 ms por millón de píxeles, va la versión fija.

## Rehacer los archivos

- **Texturas y letra:** `python3 marketing/universo-web/preparar.py marketing` (necesita numpy, pillow, OpenEXR, fonttools y brotli, y las carpetas `trailer-2/assets` y `trailer-3/tex`).
- **Tráiler:** se codifica desde `marketing/trailer-3/out/focus-trailer-3-1080-pronto.mp4` (máster, no está en git):

```bash
sh marketing/universo-web/codificar.sh MASTER.mp4 CARPETA_DE_SALIDA
```

  Salen dos copias: HEVC 1080p (`hvc1`) y H.264 720p para el resto.
- **Destellos:** el montaje original pasaba de 3 destellos por segundo (hasta 6 a los 6 s), un riesgo para personas con epilepsia fotosensible, y aquí arranca solo. `suavizar.vf` oscurece 73 cuadros sueltos y lo deja dentro del límite. Va por número de cuadro: si cambia el montaje, hay que medir otra vez. La copia de redes (`trailer-3/`) no lo lleva.
- **Cuando la app salga en el App Store:** cambiar «Muy pronto en el App Store» en `index.html` por el enlace y usar la versión del tráiler sin «pronto».

## Reglas

- El tráiler y las texturas se guardan 30 días en el navegador: si cambian, cambiar el nombre del archivo.
- No anunciar lo que la app no hace. Los textos se revisaron contra la app del 2026-12-22.
