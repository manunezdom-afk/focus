# El dibujo de cada actividad

Pedido del dueño (23-12-2026, build 65): «si digo tengo una reunión, que salgan 3 personitas animadas al lado; si digo tengo fútbol, que salga una pelota de fútbol. Dependiendo de cada actividad». Después: «hazlo un poco más minimalista los iconos». Y después: «aún más pequeños, están muy invasivos visualmente o no sé si son los colores». Y en el build 68: «quita las animaciones de los iconos que representan la actividad». Por eso son chicos, de línea fina, casi grises con un toque de color (`ActivityArtView.quiet`), sin fondo ni adornos, y **no se mueven**.

## Dónde se ven

- **Hoy:** en la tarjeta de «Lo próximo», en cada fila de «Después» (una tarjeta con una línea entre un evento y otro) y en las tareas que se reconocen.
- **Agenda:** en cada evento, y al crear o editar: el dibujo cambia mientras se escribe el nombre.
- **Focus:** en cada línea de lo que propone y de lo que quedó guardado.
- **Tareas:** al lado de las que se reconocen. Las demás quedan sin dibujo, porque uno genérico no dice nada.
- **Widgets:** el mismo símbolo y color. El widget redondo de la pantalla de bloqueo sigue con el símbolo del tipo de actividad: ahí lo ve cualquiera.

## Cómo elige

`ios-native/Focus/Models/ActivityArt.swift` lee el nombre en el iPhone, sin IA y sin internet. Manda la primera palabra concreta («reunión **en la clínica**» sigue siendo una reunión). Si no reconoce ninguna, usa el tipo de actividad del evento. Lo que viene del calendario del iPhone conserva el color de su calendario.

## Cómo se dibuja

`ios-native/Focus/Shared/ActivityArtView.swift` pone el símbolo del sistema de cada actividad, quieto. La reunión son tres personas; el diente se dibuja aparte porque el sistema no lo trae. VoiceOver no lo lee: el nombre ya lo dice. Hasta el build 67 se movían; `testTheDrawingsStayStill` cuida que no vuelvan a hacerlo.

## Agregar una actividad

1. Un `case` en `ActivityArt`, con su `symbol` (de línea, sin `.fill`, y que exista en iOS 17) y su `hue`.
2. Sus palabras en `precise`. Fuera las que confunden: «hora», «copas» o «control» solas aparecen en nombres de cualquier cosa.
3. Un título en `ActivityArtTests`.
