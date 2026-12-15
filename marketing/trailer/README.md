# Tráiler de Focus

Video de marca de 55 segundos (1920×1080, 30 fps, con música). No forma parte de la app ni del sitio: esta carpeta no se publica en usefocus.me.

## Historia

| Tiempo | Qué pasa | Texto en pantalla |
|---|---|---|
| 0–4,6 s | Lunes, 7:18. Negro y una frase. | «Tienes mucho en la cabeza.» |
| 4,6–11,4 s | Los pensamientos se acumulan y un hilo se enreda. Corte en seco. | «¿y qué más era?» |
| 11,4–13,2 s | Silencio. | «Suéltalo.» |
| 13,2–24 s | Aparece el iPhone con Hoy. Dictado y una captura escrita; Hilante responde. | «Dilo como te salga.» · «Hilante lo pone en su lugar.» |
| 24–28,8 s | Los pensamientos del inicio entran al teléfono y se vuelven pendientes. | — |
| 28,8–33,6 s | Primer plano de Pendientes; se marcan tres tareas. | «Una cosa a la vez.» |
| 33,6–38,4 s | Agenda, vista de semana. | «Tu semana, a la vista.» |
| 38,4–43,2 s | Viernes, 18:03. Se marca «Entregar el informe» y queda «Todo en orden». | — |
| 43,2–55 s | Dos hilos forman la marca orbital; ícono y nombre. | «De pendiente a hecho.» · «Focus» |

Las pantallas del teléfono son una recreación en HTML de Focus 2.0 (colores de `Theme.swift`, textos reales de la app y de Hilante). El ícono es el `AppIcon.png` de iOS.

## Archivos

- `trailer.html`, `trailer.css`, `trailer.js`: la animación. Todo es una función del tiempo (`seek(t)`), así que se ve igual en vivo que renderizada. La línea de tiempo está en `trailer.js`, sección «LÍNEA DE TIEMPO».
- `music.py`: música y sonidos, sintetizados con numpy (sin samples ni licencias de terceros). Pulso de 100 BPM desde el segundo 13,2; los cortes caen en los tiempos.
- `render.cjs`: captura cuadro a cuadro con Playwright y une todo con ffmpeg.
- `shot.cjs`: captura cuadros sueltos para revisar (`node shot.cjs /tmp/cuadros 12.4 30.6`).
- `fonts/`: Instrument Serif (licencia OFL). Los titulares usan Inter Display, que debe estar instalada en la máquina que renderiza.

## Regenerar

```sh
cd marketing/trailer
python3 music.py        # out/musica.wav
node render.cjs         # out/focus-trailer.mp4
```

Para verlo en vivo, sirve la raíz del repositorio (`python3 -m http.server`) y abre `/marketing/trailer/trailer.html`. Con `?t=30.6` se queda quieto en ese segundo.

`out/` no se guarda en git: el video se regenera con los comandos de arriba.
