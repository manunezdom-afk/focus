# Edit vertical de Focus

Video de 23 segundos en formato de «edit» (1080×1920, 60 fps, con música): intro en cámara lenta, drop, cortes al ritmo, sacudidas, destellos, separación de color y texto gigante. No forma parte de la app ni del sitio: esta carpeta no se publica en usefocus.me.

## Estructura

Pulso de 150 BPM: 0,4 s por tiempo y 1,6 s por compás. Todos los cortes caen en un tiempo.

| Tiempo | Qué pasa | Texto en pantalla |
|---|---|---|
| 0–3,2 s | Lunes, 7:18. Pensamientos flotando en cámara lenta, con franjas de cine. | «Tienes mil cosas en la cabeza.» |
| 3,2–6,4 s | El iPhone sale de la oscuridad. La pantalla se enciende a golpes cada vez más seguidos y todo se corta en seco. | «Suéltalo.» |
| 6,4 s | **Drop.** Se abren las franjas; el teléfono cae delante del nombre. | «FOCUS» · «Con Hilante» |
| 8,0 s | Dictado: una palabra por semicorchea. | «DILO.» · «como te salga.» |
| 9,6 s | Responde Hilante. El teléfono da una vuelta completa y cambia de pantalla. | «HILANTE LO ORDENA.» |
| 11,2 s | Seis pendientes entran al teléfono, uno por corchea. | «01…06 pendientes fuera de tu cabeza» |
| 12,8 s | Primer plano: una tarea marcada por tiempo. | «UNA · COSA · A LA · VEZ.» |
| 14,4 s | Agenda: un día por tiempo. | «LUN · MAR · JUE · VIE» · «Tu semana, a la vista» |
| 16,0 s | Las cuatro pestañas en cortes cada vez más rápidos y un zoom que se quema a blanco. | «HOY · PENDIENTES · AGENDA · HILANTE» |
| 17,6 s | Silencio. Se marca la última tarea y queda «Todo en orden». | «DE PENDIENTE A HECHO.» |
| 19,2–23,2 s | Ícono, nombre y cierre. | «Focus» · «Con Hilante. Pronto en iPhone.» · «usefocus.me» |

Las pantallas del teléfono son la misma recreación en HTML de Focus 2.0 que usa el tráiler (`../trailer/`), con los textos reales de la app y de Hilante. El ícono es el `AppIcon.png` de iOS.

## Archivos

- `edit.html`, `edit.css`, `edit.js`: la animación. Todo es una función del tiempo (`seek(t)`). El iPhone y sus estilos vienen de `../trailer/trailer.css`; la línea de tiempo está en `edit.js`, sección «LÍNEA DE TIEMPO».
- `music.py`: música sintetizada con numpy, sin samples ni licencias de terceros. Estilo phonk: cencerro afinado, 808 saturado, bombo, palmas y platillos. Los bombos caen en las semicorcheas 0, 6 y 10 de cada compás, igual que los golpes de cámara de `edit.js`.
- `render.cjs`: captura con Playwright y une con ffmpeg. Cada cuadro final promedia tres capturas (desenfoque de movimiento real). La separación de color, el resplandor, el grano y el etalonaje los aplica ffmpeg.
- `shot.cjs`: cuadros sueltos para revisar (`MOSAICO=1 node shot.cjs /tmp/cuadros 6.4 8.1 12.9`).
- `fonts/Anton-Regular.ttf`: tipografía de los rótulos (licencia OFL, incluida). Instrument Serif se toma de `../trailer/fonts/`. Inter e Inter Display deben estar instaladas en la máquina que renderiza.

## Regenerar

```sh
cd marketing/edit
python3 music.py        # out/musica.wav
node render.cjs         # out/focus-edit.mp4 (unos 20 minutos)
```

Borrador rápido a media resolución: `SCALE=0.5 FPS=30 SUB=1 node render.cjs`. Un tramo: `FROM=6 TO=9 node render.cjs`.

Para verlo en vivo, sirve la raíz del repositorio (`python3 -m http.server`) y abre `/marketing/edit/edit.html`. Con `?t=12.9` se queda quieto en ese segundo.

`out/` no se guarda en git: el video se regenera con los comandos de arriba.

## Antes de publicarlo

- Los destellos a pantalla completa son cuatro (6,4 · 12,8 · 17,6 · 19,2 s), pero el tramo 16–17,6 s tiene cortes muy rápidos. Si se publica, conviene marcar el aviso de luces intermitentes de la plataforma.
- El tercio inferior queda libre de texto importante, porque ahí TikTok e Instagram ponen la descripción y los botones.
