# El dibujo de cada actividad

Pedido del dueño (23-12-2026, build 65): «si digo tengo una reunión, que salgan 3 personitas animadas al lado; si digo tengo fútbol, que salga una pelota de fútbol. Dependiendo de cada actividad». Después: «hazlo un poco más minimalista los iconos». Y después: «aún más pequeños, están muy invasivos visualmente o no sé si son los colores». Por eso son chicos, de línea fina, casi grises con un toque de color (`ActivityArtView.quiet`), sin fondo ni adornos, y se mueven poco.

## Dónde se ven

- **Hoy:** en la tarjeta de «Lo próximo», en cada fila de «Después» (una tarjeta con una línea entre un evento y otro) y en las tareas que se reconocen.
- **Agenda:** en cada evento, y al crear o editar: el dibujo cambia mientras se escribe el nombre.
- **Focus:** en cada línea de lo que propone y de lo que quedó guardado.
- **Tareas:** al lado de las que se reconocen. Las demás quedan sin dibujo, porque uno genérico no dice nada.
- **Widgets:** el mismo símbolo y color, quieto (iOS no anima los widgets). El widget redondo de la pantalla de bloqueo sigue con el símbolo del tipo de actividad: ahí lo ve cualquiera.

## Cómo elige

`ios-native/Focus/Models/ActivityArt.swift` lee el nombre en el iPhone, sin IA y sin internet. Manda la primera palabra concreta («reunión **en la clínica**» sigue siendo una reunión). Si no reconoce ninguna, usa el tipo de actividad del evento. Lo que viene del calendario del iPhone conserva el color de su calendario.

## Cómo se mueve

`ios-native/Focus/Shared/ActivityArtView.swift` pone el símbolo del sistema de cada actividad y lo anima con Core Animation, fuera del hilo de la app. La reunión son tres personas que se asoman de a una; las pelotas botan y giran; el resto da un saltito, se mece, avanza un poco o respira. Se mueve un momento y descansa. Queda quieto con «Reducir movimiento», y se mueve una sola vez con el modo de bajo consumo y en las tareas. VoiceOver no lo lee: el nombre ya lo dice.

En las pruebas de interfaz está quieto, salvo con `--activity-motion`.

## Agregar una actividad

1. Un `case` en `ActivityArt`, con su `symbol` (de línea, sin `.fill`, y que exista en iOS 17) y su `hue`.
2. Sus palabras en `precise`. Fuera las que confunden: «hora», «copas» o «control» solas aparecen en nombres de cualquier cosa.
3. Su gesto en `parts`.
4. Un título en `ActivityArtTests`.
